# frozen_string_literal: true

module Ai
  module FlowTriggers
    # Decides whether an autonomous trigger may start a run as its dedicated service account.
    # `RunService` calls it for autonomous runs, so the checks live in one place.
    #
    # Feature flags stay with the callers. A refusal is an error response.
    # It may demote the account's membership to the flow's role, so callers run it once,
    # right before the run.
    class AuthorizeAutonomousRunService
      EXCESS_ACCESS_MESSAGE = 'The service account holds more access than the flow, and could not be adjusted'

      def initialize(project:, flow_trigger:, current_user: nil, parent_workflow: nil)
        @project = project
        @flow_trigger = flow_trigger
        @current_user = current_user
        @parent_workflow = parent_workflow
      end

      def execute
        refusal || ServiceResponse.success
      end

      private

      attr_reader :project, :flow_trigger, :current_user, :parent_workflow

      def refusal
        unless flow_trigger.autonomous_only?
          return ServiceResponse.error(
            message: 'flow trigger does not support autonomous execution',
            reason: :autonomous_trigger_source_not_permitted
          )
        end

        if current_user || parent_workflow
          return ServiceResponse.error(
            message: 'autonomous execution cannot act for a user',
            reason: :autonomous_execution_with_user
          )
        end

        # Ahead of the eligibility check, so an account someone raised to Owner is demoted, not refused.
        if reconcile_role_leaves_excess_access?
          return ServiceResponse.error(message: EXCESS_ACCESS_MESSAGE, reason: :excess_service_account_access)
        end

        validator = ::Ai::FlowTriggers::AutonomousServiceAccountEligibilityValidator.new(service_account, project)
        return ServiceResponse.error(message: validator.errors.full_messages.join(', ')) unless validator.valid?

        return unless catalog_item&.third_party_flow? &&
          !Ability.allowed?(service_account, :execute_ai_catalog_item,
            catalog_consumer.authorization_subject(project:))

        ServiceResponse.error(message: 'service account not permitted to execute external agent')
      end

      # @note Nothing observes a change to the flow account's role, so the dedicated account can
      #   arrive at a run holding a role the flow no longer has. Reconciling here keeps that
      #   window to the run itself, the only moment the account can act.
      def reconcile_role_leaves_excess_access?
        return false unless flow_trigger.autonomous_service_account_id

        ::Ai::FlowTriggers::SyncAutonomousServiceAccountRoleService.new(
          project: project,
          item_consumer: catalog_consumer,
          service_account_id: flow_trigger.autonomous_service_account_id
        ).execute.payload[:excess_access]
      end

      def service_account
        flow_trigger.service_account
      end

      def catalog_consumer
        flow_trigger.ai_catalog_item_consumer
      end

      def catalog_item
        catalog_consumer&.item
      end
    end
  end
end
