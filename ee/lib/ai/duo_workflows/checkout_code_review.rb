# frozen_string_literal: true

module Ai
  module DuoWorkflows
    # Whether to advertise the checkout_code_review capability, which lets the Duo CLI
    # run /review through its review tool for a project.
    module CheckoutCodeReview
      REVIEW_TOOL_NAME = 'mcp__duo__review'

      module_function

      def advertised?(user:, project:)
        tool_verdict(user: user, project: project).present?
      end

      # @note Duo Workflow Service drops a tool with no first-party verdict or a deny, so /review has nothing to call.
      def tool_verdict(user:, project:)
        return unless project
        return unless Feature.enabled?(:duo_cli_checkout_review, user)

        return unless ::Gitlab::Duo::CodeReview.standard_available?(project: project)

        verdict = review_tool_verdict(project, user)
        return if verdict.blank? || verdict == ::Ai::ToolRules::Permissions::DENY

        verdict
      end

      def review_tool_verdict(project, user)
        root = project.root_ancestor
        # The token names no first-party tool for this group, whatever the paying group resolves.
        return unless ::Ai::ToolRules::FirstPartyTools.for(root).include?(REVIEW_TOOL_NAME)

        surface = ::Ai::ToolRules::GovernanceSurface.for_local_caller(container: project)

        ::Ai::ToolRules::ResolutionService.session_payload(
          namespace: root, surface: surface, project: project, user: user
        )&.dig(:first_party_tools, REVIEW_TOOL_NAME)
      end
      private_class_method :review_tool_verdict
    end
  end
end
