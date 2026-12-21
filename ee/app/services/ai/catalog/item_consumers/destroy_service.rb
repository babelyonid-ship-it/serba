# frozen_string_literal: true

module Ai
  module Catalog
    module ItemConsumers
      class DestroyService
        include EventsTracking
        include Gitlab::HandlesRemovalOf
        include ::Ai::DapFactory::WriterLease

        handles_removal_of :ai_catalog_item_consumer_variables, by: :delete_variables

        def initialize(item_consumer, current_user, lease_held: false)
          @current_user = current_user
          @item_consumer = item_consumer
          @lease_held = lease_held
        end

        def execute
          return error_no_permissions unless allowed?
          return error_foundational_flow_group_disable if foundational_flow_group_consumer?
          return disable unless software_factory_project_consumer?
          return destroy_factory_managed_triggers || disable if lease_held

          # The lease Sync, Publish and Reconcile hold, so a running reconcile cannot add a trigger after the deletes.
          result = with_writer_lease(item_consumer.project) { destroy_factory_managed_triggers || disable }
          return error_factory_busy if result.reason == :lease_taken

          result
        end

        private

        attr_reader :current_user, :item_consumer, :lease_held

        def disable
          error_messages = nil

          flow_triggers_before_delete = item_consumer.flow_triggers.to_a

          ApplicationRecord.transaction do
            successfully_deleted, error_messages = remove_service_account_from_project
            raise ActiveRecord::Rollback unless successfully_deleted

            remove_service_account_from_all_projects
            revoke_autonomous_accounts

            successfully_deleted, error_messages = delete_item_consumer
            raise ActiveRecord::Rollback unless successfully_deleted
          end

          return error(error_messages) unless error_messages.nil?

          track_item_consumer_event(item_consumer, 'delete_ai_catalog_item_consumer', flow_triggers_before_delete)
          send_audit_events(item_consumer, audit_event_name)
          audit_inherited_disablement_in_descendants
          ServiceResponse.success(payload: { item_consumer: item_consumer })
        end

        def audit_event_name
          "disable_ai_catalog_#{item_consumer.item.item_type}"
        end

        def allowed?
          Ability.allowed?(current_user, :admin_ai_catalog_item_consumer, item_consumer)
        end

        def foundational_flow_group_consumer?
          item_consumer.item.foundational_flow? && item_consumer.group.present?
        end

        def software_factory_project_consumer?
          item_consumer.software_factory? && item_consumer.project_id.present?
        end

        # @note One by one and outside the consumer's transaction, so each delete is audited and revokes its account.
        def destroy_factory_managed_triggers
          item_consumer.factory_managed_triggers.each do |trigger|
            # `execute` already checked admin_ai_catalog_item_consumer. Skipping delete_ai_flow_trigger lets a user
            # without GitLab Duo Agent Platform access still turn off the Software Factory.
            result = ::Ai::FlowTriggers::DestroyService
              .new(trigger: trigger, current_user: current_user, skip_authorization: true).execute
            return error(result.message) if result.error?
          end

          nil
        end

        def delete_item_consumer
          delete_variables

          if item_consumer.destroy
            [true, nil]
          else
            [false, item_consumer.errors.full_messages]
          end
        end

        def delete_variables
          ::Ai::Catalog::ItemConsumerVariable.for_item_consumer(item_consumer).delete_all
        end

        def remove_service_account_from_project
          service_account_id = item_consumer.parent_item_consumer&.service_account_id
          return [true, nil] if service_account_id.nil? || item_consumer.project.nil?

          member = item_consumer.project.team.find_member(service_account_id)

          return [true, nil] if member.nil?

          Members::DestroyService.new(member, current_user: current_user, skip_authorization: true).execute

          return [true, nil] if member.destroyed?

          errors = member.errors.full_messages.map { |err| "Service account membership: #{err}" }

          [false, errors]
        end

        def audit_inherited_disablement_in_descendants
          return unless item_consumer.inheritance? && item_consumer.group_id

          author_id = current_user.id
          group_id = item_consumer.group_id
          item_id = item_consumer.ai_catalog_item_id
          event_name = audit_event_name
          disabled_at = Time.current.iso8601(6)
          ip_address = ::Gitlab::RequestContext.instance.client_ip

          item_consumer.run_after_commit_or_now do
            ::Ai::Catalog::ItemConsumers::AuditInheritedEnablementWorker.perform_async(
              author_id, group_id, item_id, event_name, { 'created_at' => disabled_at, 'ip_address' => ip_address }
            )
          end
        end

        def remove_service_account_from_all_projects
          return if item_consumer.service_account.nil? || item_consumer.group.nil?

          # Set user_id variable for the run_after_commit context
          user_id = current_user.id

          item_consumer.run_after_commit do
            Ai::Catalog::DeleteServiceAccountMembersFromHierarchyWorker.perform_async(
              user_id, service_account.id, group.id,
              { 'skip_authorization' => true }
            )
          end
        end

        # @note The triggers of this configuration and of its project configurations are deleted by cascade.
        def revoke_autonomous_accounts
          ::Ai::FlowTriggers::RevokeAutonomousAccountAccessWorker.revoke_after_commit(
            current_user.id, ::Ai::Catalog::ItemConsumer.self_and_child_item_consumers(item_consumer.id)
          )
        end

        def error_no_permissions
          error("You don't have permission to disable this agent or flow")
        end

        def error_foundational_flow_group_disable
          error(
            s_("AICatalog|Foundational flows can only be disabled for a group in the group's GitLab Duo settings")
          )
        end

        def error(message)
          ServiceResponse.error(message: Array(message))
        end

        def error_factory_busy
          error(s_('DapSoftwareFactory|The Software Factory is being updated. Try again in a few minutes.'))
        end
      end
    end
  end
end
