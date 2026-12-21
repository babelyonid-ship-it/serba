# frozen_string_literal: true

module Ai
  module Catalog
    module Items
      class BaseDestroyService < Ai::Catalog::BaseService
        SERVICE_ACCOUNT_REMOVAL_DELAY = 1.second
        SERVICE_ACCOUNT_REMOVAL_BATCH_SIZE = 100
        SERVICE_ACCOUNT_REMOVAL_BATCH_DELAY = 30.seconds

        def initialize(project:, current_user:, params:)
          @item = params[:item]
          super
        end

        def execute
          return error_no_permissions unless allowed?
          return error_no_item unless valid?

          latest_version_before_delete = item.latest_version

          result = force_hard_delete? ? perform_hard_delete : perform_soft_delete

          if result.success?
            track_deletion_event(latest_version_before_delete)
            track_deletion_audit_event
          end

          result
        end

        private

        attr_reader :item

        def allowed?
          allowed = super && Ability.allowed?(current_user, :delete_ai_catalog_item, item)

          if force_hard_delete? # rubocop:disable Style/IfUnlessModifier -- Improves readability
            allowed &= Ability.allowed?(current_user, :force_hard_delete_ai_catalog_item)
          end

          allowed
        end

        def valid?
          !!item
        end

        def success
          ServiceResponse.success
        end

        def error_no_item
          error('Agent or flow not found')
        end

        def perform_hard_delete
          service_account_group_id_pairs = []

          item.class.transaction do
            # The triggers of the consumers are deleted by cascade.
            ::Ai::FlowTriggers::RevokeAutonomousAccountAccessWorker.revoke_after_commit(current_user.id, item.consumers)

            item.consumers.each_batch(of: ApplicationRecord::MAX_PLUCK) do |batch|
              service_account_group_id_pairs.concat(batch.service_account_group_id_pairs)
              batch.delete_all
            end

            item.dependents.each_batch do |batch|
              batch.delete_all
            end

            item.destroy
          end

          remove_service_accounts_from_group_hierarchies(service_account_group_id_pairs)

          ServiceResponse.success
        end

        # @note `delete_all` skips ItemConsumers::DestroyService, which removes each group consumer's service
        #   account from the group's projects. The jobs are spread out, so other groups' removal jobs run between them.
        def remove_service_accounts_from_group_hierarchies(service_account_group_id_pairs)
          return if service_account_group_id_pairs.empty?

          args_list = service_account_group_id_pairs.uniq.map do |service_account_id, group_id|
            [current_user.id, service_account_id, group_id, { 'skip_authorization' => true }]
          end

          # rubocop:disable Scalability/BulkPerformWithContext -- the request's context, with current_user, applies
          Ai::Catalog::DeleteServiceAccountMembersFromHierarchyWorker.bulk_perform_in(
            SERVICE_ACCOUNT_REMOVAL_DELAY, args_list,
            batch_size: SERVICE_ACCOUNT_REMOVAL_BATCH_SIZE, batch_delay: SERVICE_ACCOUNT_REMOVAL_BATCH_DELAY
          )
          # rubocop:enable Scalability/BulkPerformWithContext
        end

        def perform_soft_delete
          result = destroy_item_consumer
          return result if result.error?

          destroy_item_with_strategy
        end

        def destroy_item_consumer
          consumer = project.ai_catalog_item_consumers.for_item(item).first

          return ServiceResponse.success unless consumer

          Ai::Catalog::ItemConsumers::DestroyService.new(consumer, current_user).execute
        end

        def destroy_item_with_strategy
          success = if item.consumers.any? || item.dependents.any?
                      item.soft_delete
                    else
                      item.destroy
                    end

          success ? ServiceResponse.success : error(item.errors.full_messages)
        end

        def force_hard_delete?
          params[:force_hard_delete] == true
        end

        def track_deletion_event(version)
          track_ai_item_events(
            'delete_ai_catalog_item',
            tracking_properties_for(item, version: version).merge(hard_deleted: force_hard_delete?.to_s)
          )
        end

        def track_deletion_audit_event
          send_audit_events("delete_ai_catalog_#{item.item_type}", item)
        end
      end
    end
  end
end
