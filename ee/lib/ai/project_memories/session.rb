# frozen_string_literal: true

module Ai
  module ProjectMemories
    # The session a project memory call comes from, read from the caller's token like
    # Ai::ToolRules::McpCallerSurface. A user's own token not bound to a workflow is the user acting directly.
    class Session
      include ::Gitlab::Utils::StrongMemoize

      def initialize(access_token:, user:)
        @access_token = access_token
        @user = user
      end

      def workflow
        return unless bound?

        workflow_id = ::Ai::DuoWorkflows::WorkflowTokenScope.workflow_id_from(scopes)
        workflow = ::Ai::DuoWorkflows::Workflow.find_by_id(workflow_id) if workflow_id

        workflow if workflow && ::Ability.allowed?(user, :read_duo_workflow, workflow)
      end
      strong_memoize_attr :workflow

      # @note Pins a session to its project, so a prompt injection can't reach another project's memory.
      #   Chains with no human at the root, such as scheduled runs and their children, get no memory.
      def allows?(project)
        return user_acting_directly? unless bound?
        return false unless workflow

        workflow.project_id == project.id &&
          ::Ai::FlowTriggers::CallerContext.new(parent_workflow: workflow).root_human.present?
      end

      # @note Interactive means a human can answer prompts, such as tool approvals, during the session.
      #   Duo Workflow Service halts on approvals by the same flag, which is set only when the session is created.
      #   Flow triggers and chained child sessions leave it at its default `true` for unattended runs, so
      #   they never count.
      def interactive?
        return user_acting_directly? unless bound?
        return false unless workflow
        return false if workflow.source_flow_trigger? || workflow.triggered_by_flow?

        workflow.allow_agent_to_request_user
      end
      strong_memoize_attr :interactive?

      private

      attr_reader :access_token, :user

      # @note A composite identity or a personal agent is always an agent. Flow triggers hand CI jobs unbound
      #   composite tokens, and a personal agent's token runs as its owner.
      def user_acting_directly?
        return false if ::Gitlab::Auth::PersonalAgent.acting_for?(user)

        !::Gitlab::Auth::Identity.fabricate(user)&.composite?
      end

      def bound?
        ::Ai::DuoWorkflows::WorkflowTokenScope.bound?(scopes)
      end

      def scopes
        access_token.respond_to?(:scopes) ? access_token.scopes : []
      end
    end
  end
end
