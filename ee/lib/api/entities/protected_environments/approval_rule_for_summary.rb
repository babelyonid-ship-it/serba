# frozen_string_literal: true

module API
  module Entities
    module ProtectedEnvironments
      class ApprovalRuleForSummary < ApprovalRule
        # The rule's deployment_approvals association holds every deployment's
        # approvals; the summary attaches only this deployment's to each rule.
        expose :approvals_for_summary, as: :deployment_approvals,
          using: ::API::Entities::Deployments::Approval, documentation: { is_array: true }

        private

        # @note A group rule can name a group that readers of the deployment cannot
        #   see, so the group's id and name are shown only to users who can read it.
        # @return [Integer, nil]
        def group_id
          object.group_id if group_readable?
        end

        # @return [String, nil]
        def humanize
          object.humanize if group_readable?
        end

        # @return [Boolean]
        def group_readable?
          !object.group_type? || Ability.allowed?(options[:current_user], :read_group, object.group)
        end
      end
    end
  end
end
