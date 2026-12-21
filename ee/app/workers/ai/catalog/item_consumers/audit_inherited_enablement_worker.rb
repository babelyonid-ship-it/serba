# frozen_string_literal: true

module Ai
  module Catalog
    module ItemConsumers
      class AuditInheritedEnablementWorker
        include ApplicationWorker

        BATCH_SIZE = 100
        MAX_RUNTIME = 45.seconds
        RESCHEDULE_DELAY = 10.seconds

        feature_category :ai_catalog_curation
        data_consistency :delayed
        urgency :low
        # Events already written for this change are skipped, so retries and interrupted runs write nothing twice.
        idempotent!
        concurrency_limit -> { 10 }

        defer_on_database_health_signal :gitlab_main, %i[project_audit_events], 10.minutes

        # @note Args are denormalized because disablement destroys the consumer before this runs.
        def perform(author_id, group_id, item_id, event_name, options = {})
          author = User.find_by_id(author_id)
          group = Group.find_by_id(group_id)
          item = ::Ai::Catalog::Item.find_by_id(item_id)

          return if author.nil? || group.nil? || item.nil?

          messages = audit_messages(item, group, event_name, options['pinned_version'])
          return if messages.empty?

          context = audit_context(author, group, item, event_name, options)
          limiter = Gitlab::Metrics::RuntimeLimiter.new(MAX_RUNTIME)

          project_namespace_iterator(group, options['cursor']).each_batch(of: BATCH_SIZE) do |ids, next_cursor|
            audit_batch(Project.by_project_namespace(ids).with_route, context, messages)

            next if next_cursor[:depth].empty? || !limiter.over_time?

            self.class.perform_in(
              RESCHEDULE_DELAY, author_id, group_id, item_id, event_name,
              options.merge('cursor' => next_cursor.stringify_keys)
            )
            break
          end
        end

        private

        def audit_messages(item, group, event_name, pinned_version)
          service_class = ::Ai::Catalog::Items::BaseAuditEventMessageService.for_item(item)
          return [] if service_class.nil?

          params = {
            scope: 'project',
            inherited_from: group.full_path,
            pinned_version: pinned_version
          }.compact

          service_class.new(event_name, item, params).messages
        end

        # @note The job has no request, so without the change's IP address the author's last sign-in IP is used.
        def audit_context(author, group, item, event_name, options)
          {
            name: event_name,
            author: author,
            scope: group,
            target: item,
            target_details: "#{item.name} (ID: #{item.id})",
            created_at: Time.zone.parse(options['created_at']),
            ip_address: options['ip_address']
          }
        end

        def project_namespace_iterator(group, cursor)
          cursor = cursor&.symbolize_keys
          cursor = { current_id: group.id, depth: [group.id] } unless cursor && cursor_in_group?(cursor, group)

          Gitlab::Database::NamespaceEachBatch.new(namespace_class: Namespaces::ProjectNamespace, cursor: cursor)
        end

        # @note The iterator stops when the cursor's namespace is gone, and walks another tree if it moved.
        #   Either way, start over from the group: projects that already have the events are skipped.
        def cursor_in_group?(cursor, group)
          Namespace.find_by_id(cursor[:current_id])&.traversal_ids&.include?(group.id) || false
        end

        # @note Each pushed hash overrides the context's group scope, and the batch is written in one insert.
        def audit_batch(projects, context, messages)
          audited_ids = already_audited_project_ids(projects, context)

          # The event queue lives in the request store, and events pushed without one are dropped.
          ::Gitlab::SafeRequestStore.ensure_request_store do
            ::Gitlab::Audit::Auditor.audit(context) do
              projects.each do |project|
                next if audited_ids.include?(project.id)

                messages.each { |message| ::Gitlab::Audit::EventQueue.push(scope: project, message: message) }
              end
            end
          end
        end

        # @note The time of the change, the author and the event name together identify this change's events.
        def already_audited_project_ids(projects, context)
          ::AuditEvents::ProjectAuditEvent
            .by_project(projects.map(&:id))
            .by_author_id(context[:author].id)
            .created_after(context[:created_at])
            .created_before(context[:created_at])
            .select(:project_id, :event_name)
            .filter_map { |event| event.project_id if event.event_name == context[:name] }
            .to_set
        end
      end
    end
  end
end
