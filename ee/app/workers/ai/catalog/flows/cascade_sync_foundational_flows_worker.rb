# frozen_string_literal: true

module Ai
  module Catalog
    module Flows
      class CascadeSyncFoundationalFlowsWorker
        include ApplicationWorker

        BATCH_SIZE = 100
        RATE_LIMITED_RETRY_DELAY = 1.hour
        # Shorter than the delay, so a retry that is limited again can schedule the next one.
        RATE_LIMITED_RETRY_LEASE_TIMEOUT = 55.minutes
        # Short enough that a deploy rarely interrupts a run, and that a run usually finishes before its
        # deduplication key expires.
        MAX_RUNTIME = 3.minutes
        # Longer than one batch takes, and renewed after every batch, so it only runs out when a run dies.
        RUN_LEASE_TIMEOUT = 5.minutes

        data_consistency :delayed
        feature_category :ai_abstraction_layer
        urgency :low
        worker_has_external_dependencies!
        idempotent!
        deduplicate :until_executed, if_deduplicated: :reschedule_once
        concurrency_limit -> { 10 }
        defer_on_database_health_signal :gitlab_main,
          [:namespace_settings, :project_settings, :namespaces, :projects],
          1.minute

        # @note The flow references are unused: the sync reads the current settings and flow selection when it runs.
        def self.idempotency_arguments(arguments)
          group_id, user_id, _flow_references = arguments

          [group_id, user_id]
        end

        # @note Use instead of perform_async for a change, so the next run starts from the first project.
        def self.perform_async_from_start(group_id, user_id, flow_references = nil)
          ::Ai::Catalog::Flows::CascadeSyncProgress.new(group_id, user_id).start_new_generation

          perform_async(group_id, user_id, flow_references)
        end

        def perform(group_id, user_id = nil, _flow_references = nil)
          # Query count seems to grow with the number of foundational flows
          # and is worth revisiting for optimization.
          # See https://gitlab.com/gitlab-org/gitlab/-/issues/598945.
          Gitlab::QueryLimiting.disable!('https://gitlab.com/gitlab-org/gitlab/-/issues/598945', new_threshold: 220)

          group = Group.find_by_id(group_id)
          return unless group

          user = user_id ? User.find_by_id(user_id) : nil

          if Feature.enabled?(:cascade_sync_foundational_flows_in_short_runs, group.root_ancestor)
            sync_in_short_runs(group, user, user_id)
            return
          end

          seed_foundational_flows

          group_result = sync_groups(group, user)

          sync_projects_optimized(group, user)

          retry_later_if_rate_limited(group_result, group_id, user_id)
        end

        private

        # @note A throttled flow has no service account yet, so the sync runs again when the limit resets.
        #   The lease keeps one retry for each group, because deduplication skips scheduled jobs.
        def retry_later_if_rate_limited(result, group_id, user_id)
          return unless rate_limited?(result)

          schedule_rate_limited_retry(group_id, user_id)
        end

        # @note Returns false when a retry is already scheduled for the group.
        def schedule_rate_limited_retry(group_id, user_id)
          return false unless rate_limited_retry_lease(group_id).try_obtain

          self.class.perform_in(RATE_LIMITED_RETRY_DELAY, group_id, user_id)
          true
        end

        # @note Returns how long until the group's next retry fires, whether this call scheduled it or another did. A
        #   retry's lease ends RATE_LIMITED_RETRY_DELAY - RATE_LIMITED_RETRY_LEASE_TIMEOUT before the retry fires.
        def rate_limited_retry_delay(group_id, user_id)
          return RATE_LIMITED_RETRY_DELAY if schedule_rate_limited_retry(group_id, user_id)

          lease_time_left = rate_limited_retry_lease(group_id).ttl.to_i.seconds
          lease_time_left + RATE_LIMITED_RETRY_DELAY - RATE_LIMITED_RETRY_LEASE_TIMEOUT
        end

        def rate_limited?(result)
          Array(result.payload[:failures]).any? { |failure| failure[:reason] == :rate_limited }
        end

        def rate_limited_retry_lease(group_id)
          ::Gitlab::ExclusiveLease.new(
            "ai_catalog_cascade_sync_foundational_flows:rate_limited_retry:#{group_id}",
            timeout: RATE_LIMITED_RETRY_LEASE_TIMEOUT
          )
        end

        # @note Takes the user_id job argument as well as the user, because it identifies the sync even if the user
        #   was deleted.
        def sync_in_short_runs(group, user, user_id)
          lease = obtain_run_lease(group.id, user_id)
          unless lease
            log_extra_metadata_on_done(:short_runs, { skipped: 'another run holds the lease' })
            return
          end

          progress = ::Ai::Catalog::Flows::CascadeSyncProgress.new(group.id, user_id)

          begin
            finished = walk_in_one_run(group, user, user_id, progress, lease)
          ensure
            lease.cancel
          end

          # Queued after the lease is released, so the next run can take it even if this job has no deduplication key
          # and the next run starts straight away. A finished run queues one if a change or a rate-limit retry arrived
          # meanwhile, because the run queued for it may have found the lease taken and left.
          self.class.perform_async(group.id, user_id) if !finished || progress.generation_changed? ||
            progress.group_sync_due?

          nil
        end

        # @note Returns nil when another run for the group and user holds the lease. The lease's UUID is the job ID,
        #   so a job that Sidekiq requeues after a deploy stopped it takes back the lease it held: `renew` succeeds
        #   only for the same UUID.
        def obtain_run_lease(group_id, user_id)
          key = "ai_catalog_cascade_sync_foundational_flows:#{group_id}:#{user_id || 'none'}:run"
          lease = Gitlab::ExclusiveLease.new(key, uuid: jid, timeout: RUN_LEASE_TIMEOUT.to_i)

          lease if lease.try_obtain || lease.renew
        end

        # @note Returns whether the walk reached the last project.
        def walk_in_one_run(group, user, user_id, progress, lease)
          cursor = start_walk(group, user, user_id, progress)

          limiter = Gitlab::Metrics::RuntimeLimiter.new(MAX_RUNTIME)
          batches = 0
          # Renewed before the first batch as well, because seeding and the group sync can take a while.
          stopped = lost_lease = !lease.renew

          unless stopped
            sync_projects_optimized(group, user, cursor: cursor) do |new_cursor|
              batches += 1
              # An empty depth means the walk has finished.
              next if new_cursor[:depth].empty?

              # Another run may hold the lease now, so stop before saving this cursor over its progress.
              stopped = lost_lease = !lease.renew
              break if stopped

              progress.commit(new_cursor)
              next unless limiter.over_time?

              stopped = true
              break
            end
          end

          unless stopped
            if cursor && !Gitlab::Database::NamespaceEachBatch.resumable?(cursor)
              # The walk also ends when the namespace it resumed from is deleted during the run, so carry on from
              # the last saved cursor rather than finish.
              stopped = true
            else
              progress.finish
            end
          end

          log_extra_metadata_on_done(:short_runs,
            { resumed: cursor.present?, batches: batches, finished: !stopped, lost_lease: lost_lease })
          !stopped
        end

        # @note Returns the cursor to resume from, or nil to walk from the first project after seeding and syncing the
        #   group.
        def start_walk(group, user, user_id, progress)
          cursor = progress.saved_cursor

          if cursor && !Gitlab::Database::NamespaceEachBatch.resumable?(cursor)
            # Logged apart from a new sync, because on a large group this is the costly restart.
            log_extra_metadata_on_done(:short_runs_discarded_cursor, true)
            cursor = nil
          end

          if cursor
            return cursor unless progress.group_sync_due?
            # Once a rate-limited group sync succeeds, walk from the first project, because the projects already
            # walked didn't get the throttled flows.
            return cursor unless sync_groups_in_short_runs(group, user, user_id, progress)

            progress.finish
            seed_foundational_flows
            return
          end

          seed_foundational_flows
          sync_groups_in_short_runs(group, user, user_id, progress)
          nil
        end

        # @note Returns whether the group sync succeeded. A rate-limited one is due again after the retry delay.
        def sync_groups_in_short_runs(group, user, user_id, progress)
          result = sync_groups(group, user)

          unless rate_limited?(result)
            progress.clear_deferred_group_sync
            return true
          end

          # Due when the group's next retry fires, so that retry syncs the group even if an earlier due time was
          # cleared since it was scheduled.
          progress.defer_group_sync(rate_limited_retry_delay(group.id, user_id))
          false
        end

        def seed_foundational_flows
          ::Ai::Catalog::Flows::SeedFoundationalFlowsService.new.execute
        end

        def project_namespace_iterator(group, cursor)
          cursor ||= { current_id: group.id, depth: [group.id] }
          Gitlab::Database::NamespaceEachBatch.new(namespace_class: Namespaces::ProjectNamespace, cursor: cursor)
        end

        def sync_groups(group, user)
          ::Ai::Catalog::Flows::SyncFoundationalFlowsService.new(
            group,
            current_user: user
          ).execute
        end

        # @note Resumes from cursor, or starts from the first project when it's nil. After each batch, yields the
        #   cursor for where the next batch starts.
        def sync_projects_optimized(group, user, cursor: nil)
          foundational_item_ids = Item.foundational_flow_ids
          parent_consumers = fetch_parent_consumers(group)
          catalog_items = fetch_catalog_items
          flow_triggers_by_item = build_flow_triggers_map(catalog_items)
          root_service_account_ids = nil
          # Availability depends only on the root group, which every project here shares.
          flows_available = ::Gitlab::Llm::StageCheck.available?(group.root_ancestor, :foundational_flows)

          project_namespace_iterator(group, cursor).each_batch(of: BATCH_SIZE) do |project_namespace_ids, new_cursor|
            projects = Project
              .by_project_namespace(project_namespace_ids)
              .with_project_setting
              .with_enabled_foundational_flow_records
              .preload(:group, :project_namespace) # rubocop:disable CodeReuse/ActiveRecord -- the settings checks read both

            eligible_projects, disabled_projects = partition_by_eligibility(projects, flows_available)

            if disabled_projects.any?
              root_service_account_ids ||= ItemConsumer.group_consumer_service_account_ids(
                group.root_ancestor, foundational_item_ids
              )

              ::Ai::Catalog::Flows::RemoveProjectFoundationalFlowsService.new(
                disabled_projects,
                catalog_item_ids: foundational_item_ids,
                current_user: user,
                root_service_account_ids: root_service_account_ids
              ).execute
            end

            # Removing works without a user; adding needs one.
            if user && parent_consumers.any? && catalog_items.any?
              ::Ai::Catalog::Flows::SyncBatchFoundationalFlowsService.new(
                eligible_projects,
                parent_consumers: parent_consumers,
                catalog_items: catalog_items,
                flow_triggers_by_item: flow_triggers_by_item,
                current_user: user
              ).execute
            end

            yield new_cursor if block_given?
          end
        end

        # @note Projects whose settings turn flows off are disabled. The rest are eligible only while flows are
        #   available, and are otherwise left alone.
        def partition_by_eligibility(projects, flows_available)
          eligible_projects = []
          disabled_projects = []

          projects.each do |project|
            if ::Ai::Catalog::Flows::SystemProvisioningAuthorization.disabled_by_settings?(project)
              disabled_projects << project
            elsif flows_available
              eligible_projects << project
            end
          end

          [eligible_projects, disabled_projects]
        end

        def fetch_parent_consumers(group)
          target_ids = group.enabled_flow_catalog_item_ids
          return {} if target_ids.empty?

          group.root_ancestor.ai_catalog_item_consumers
            .direct
            .for_catalog_items(target_ids)
            .with_service_account
            .index_by(&:ai_catalog_item_id)
        end

        def fetch_catalog_items
          Item.with_ids(Item.foundational_flow_ids).index_by(&:id)
        end

        def build_flow_triggers_map(catalog_items)
          catalog_items.transform_values do |item|
            item.foundational_flow&.triggers
          end.compact
        end
      end
    end
  end
end
