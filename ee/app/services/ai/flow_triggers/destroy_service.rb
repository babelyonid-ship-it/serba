# frozen_string_literal: true

module Ai
  module FlowTriggers
    # Deletes an automation (an `Ai::FlowTrigger`) and blocks its dedicated account in the same transaction, so a
    # deleted automation never leaves a usable service account behind. `skip_authorization: true` is for callers
    # that have already authorized the delete, and is never set from user input.
    class DestroyService < BaseService
      def initialize(trigger:, current_user:, skip_authorization: false)
        @trigger = trigger
        @current_user = current_user
        @skip_authorization = skip_authorization
      end

      def execute
        return unauthorized_error unless @skip_authorization || authorized?

        dedicated_account = @trigger.autonomous_service_account
        deleted = delete_and_block_dedicated_account
        return ServiceResponse.error(message: 'Failed to delete the flow trigger') unless deleted

        revoke_autonomous_account_access(dedicated_account, @trigger)
        audit_flow_trigger('flow_trigger_deleted', @trigger)
        ServiceResponse.success
      rescue BlockDedicatedServiceAccountService::BlockFailedError => e
        e.response
      end

      private

      def authorized?
        Ability.allowed?(current_user, :delete_ai_flow_trigger, @trigger)
      end

      def unauthorized_error
        ServiceResponse.error(message: s_('AICatalog|You have insufficient permissions'),
          reason: ERROR_REASON_UNAUTHORIZED)
      end

      def delete_and_block_dedicated_account
        ApplicationRecord.transaction do
          raise ActiveRecord::Rollback unless @trigger.destroy

          BlockDedicatedServiceAccountService
            .new(@trigger, current_user: current_user, skip_authorization: @skip_authorization).execute!
          true
        end
      end
    end
  end
end
