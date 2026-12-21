# frozen_string_literal: true

module Ai
  module Catalog
    module SoftwareFactories
      # Creates or updates the item, or soft deletes it when the file is removed. When the owner project has enabled
      # this factory, a new version turns on the foundational flows it needs and enqueues a rebuild of its triggers.
      class PublishService
        include ::Gitlab::Loggable
        include ::Ai::DapFactory::WriterLease
        include ::Gitlab::Utils::StrongMemoize

        PATH = ::Gitlab::Ai::DapFactory::Configuration::PATH
        SyncResult = ::Ai::DapFactory::SyncResult
        AUDITED_ATTRIBUTES = %w[name description visibility].freeze

        def initialize(project:, current_user:, newrev:)
          @project = project
          @current_user = current_user
          @newrev = newrev
        end

        def execute
          result = with_writer_lease(project) { publish }
          reconcile_owner_factory(result)
          result
        end

        private

        attr_reader :project, :current_user, :newrev

        def publish
          unless ::Feature.enabled?(:ai_catalog_dap_factories, project)
            return failed(:unavailable,
              s_('DapSoftwareFactory|Publishing a Software Factory is not available for this project.'))
          end

          return superseded if superseded?

          unless Ability.allowed?(current_user, :publish_ai_catalog_software_factory, project)
            return failed(:forbidden, s_('DapSoftwareFactory|Nothing was published. The person who pushed ' \
              'does not have permission to publish a Software Factory.'))
          end

          content = read_file
          return remove_factory if content.nil?

          validator = FileValidator.new(project: project, content: content, current_user: current_user)
          result = validator.validate
          return invalid(result.errors) unless result.valid?

          save(validator.item)
        end

        # @note Runs after the lease is released, so the worker does not find it taken. The owner project's
        #   consumer is never pinned, so each new version changes its triggers.
        def reconcile_owner_factory(result)
          return unless result.success? && result.payload[:outcome] == :published

          consumer = ::Ai::Catalog::ItemConsumer.enabled_software_factory_for(project)
          return unless consumer && consumer.ai_catalog_item_id == result.payload[:item].id

          turn_on_flows(result.payload[:version])
          ::Ai::DapFactory::ReconcileWorker.perform_async(consumer.id, current_user.id)
        end

        def turn_on_flows(version)
          preparation = ::Ai::DapFactory::PrepareService.new(project: project, current_user: current_user,
            version: version).turn_on_flows
          return if preparation.success?

          messages = Array(preparation.message)
          save_result(SyncResult::PARTIAL, messages.map do |message|
            { 'path' => nil, 'code' => 'flow_not_turned_on', 'message' => message }
          end)

          ::Gitlab::AppJsonLogger.warn(log_payload('Software Factory flows were not turned on',
            Labkit::Fields::ERROR_MESSAGE => messages.join(', ')))
        end

        def superseded?
          head = project.repository.commit(project.default_branch)&.id
          return true unless head
          return false if head == newrev

          blobs = project.repository.blobs_at([[head, PATH], [newrev, PATH]], blob_size_limit: 0)
            .to_h { |blob| [blob.commit_id, blob.id] }

          blobs[head] != blobs[newrev]
        end

        def read_file
          project.repository.blob_at(newrev, PATH, limit: ::Gitlab::Ai::DapFactory::Schema::READ_LIMIT)&.data
        end

        def save(item)
          created = item.new_record?
          return succeeded(item, created: false, unchanged: true) if item.latest_version.persisted?

          # Read before saving: the second update! resets the item's previous_changes.
          changes = item.changes.slice(*AUDITED_ATTRIBUTES)

          ::Ai::Catalog::Item.transaction do
            item.save!
            item.update!(latest_released_version: item.latest_version)
          end

          send_audit_events(item, created: created, changes: changes)
          succeeded(item, created: created, unchanged: false)
        rescue ActiveRecord::RecordInvalid => e
          failed(:failed, e.record.errors.full_messages.to_sentence)
        end

        def send_audit_events(item, created:, changes:)
          event_type = created ? 'create_ai_catalog_software_factory' : 'update_ai_catalog_software_factory'
          messages = AuditEventMessageService.new(event_type, item, changes: changes).messages

          messages.each do |message|
            ::Gitlab::Audit::Auditor.audit(
              name: event_type,
              author: current_user,
              scope: project,
              target: item,
              target_details: "#{item.name} (ID: #{item.id})",
              message: message
            )
          end
        end

        def owner_item
          ::Ai::Catalog::Item.software_factory_for(project)
        end
        strong_memoize_attr :owner_item

        def remove_factory
          unless owner_item
            return failed(:file_removed, s_('DapSoftwareFactory|The file was removed. Nothing was published.'))
          end

          result = DestroyService.new(
            project: project, current_user: current_user, params: { item: owner_item }, lease_held: true
          ).execute

          if result.error?
            return failed(:failed, format(s_('DapSoftwareFactory|The file was removed, but the Software Factory ' \
              'was not deleted: %{errors}'), errors: Array(result.message).to_sentence))
          end

          save_result(SyncResult::SYNCED, [])

          ServiceResponse.success(payload: {
            item: owner_item, version: nil, created: false, unchanged: false, superseded: false, outcome: :deleted
          })
        end

        def succeeded(item, created:, unchanged:)
          save_result(SyncResult::SYNCED, [])

          ServiceResponse.success(payload: {
            item: item, version: item.latest_version, created: created, unchanged: unchanged, superseded: false,
            outcome: unchanged ? :unchanged : :published
          })
        end

        def superseded
          ::Gitlab::AppJsonLogger.info(log_payload('Software Factory publish skipped: a later push changed the file'))

          ServiceResponse.success(payload: {
            item: nil, version: nil, created: false, unchanged: true, superseded: true, outcome: :unchanged
          })
        end

        def invalid(errors)
          messages = errors.map do |error|
            { 'path' => error.path, 'code' => error.code.to_s, 'message' => error.message }
          end
          save_result(SyncResult::INVALID, messages)

          ServiceResponse.error(message: 'Nothing was published. Fix the errors in the file.', reason: :invalid)
        end

        def failed(reason, message)
          save_result(SyncResult::FAILED, [{ 'path' => nil, 'code' => 'failed', 'message' => message }])

          ServiceResponse.error(message: message, reason: reason)
        end

        def save_result(status, errors)
          SyncResult.new(status: status, commit_sha: newrev, synced_at: Time.current, errors: errors).save(project)
        end

        def log_payload(message, **fields)
          build_structured_payload_labkit(
            Labkit::Fields::LOG_MESSAGE => message,
            Labkit::Fields::GL_PROJECT_ID => project.id,
            **fields
          )
        end
      end
    end
  end
end
