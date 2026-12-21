# frozen_string_literal: true

module WorkItems
  module Callbacks
    class EscalationPolicy < Base
      def before_create
        assign_escalation_policy
      end

      def before_update
        assign_escalation_policy
      end

      private

      def assign_escalation_policy
        return unless params.key?(:escalation_policy_id)

        # Checks permissions and licensing, and drops the policy when it is unchanged.
        result = ::IncidentManagement::IssuableEscalationStatuses::PrepareUpdateService.new(
          work_item,
          current_user,
          { policy: escalation_policy }
        ).execute

        return unless result.success? && result[:escalation_status].present?

        work_item.assign_attributes(
          incident_management_issuable_escalation_status_attributes: result[:escalation_status]
        )
      end

      def escalation_policy
        policy_id = params[:escalation_policy_id]&.model_id
        return unless policy_id

        policy = work_item.project.incident_management_escalation_policies.find_by_id(policy_id)

        # Raise instead of returning nil, because a nil policy removes the current one.
        unless policy && Ability.allowed?(current_user, :read_incident_management_escalation_policy, policy)
          raise_error("Escalation policy not found for given ID: #{params[:escalation_policy_id]}")
        end

        policy
      end
    end
  end
end
