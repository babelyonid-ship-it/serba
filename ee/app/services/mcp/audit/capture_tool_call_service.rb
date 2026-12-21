# frozen_string_literal: true

module Mcp
  module Audit
    class CaptureToolCallService
      def initialize(current_user:, scope:, kinds:, tool_name:, arguments:, **details)
        @current_user = current_user
        @scope = scope
        @kinds = kinds
        @tool_name = tool_name
        @arguments = arguments
        @details = details
      end

      def execute
        call_root = (scope[:project] || scope[:namespace])&.root_ancestor
        return unless ::Feature.enabled?(:mcp_session_audit_events, call_root)

        container = session_container
        return unless ::Feature.enabled?(:mcp_session_audit_events, container&.root_ancestor)
        return unless container && ::Ai::Governance::AgentGovernance.enabled_for?(container)

        kept = ::AuditEvents::AiAuditEvents::Settings.stored_or_streamed?(container, source: :mcp)
        # With ai_governance_session_gate off, the session row is still created, because it shows on the dashboard.
        return if !kept && ::Ai::Governance::AgentGovernance.session_gate_enabled?(container)

        session = ::Mcp::Audit::ResolveSessionService.new(current_user: current_user, container: container).execute
        return unless session && kept

        ::Ai::DuoWorkflows::ProcessAuditEventsWorker.perform_async(events(session))
      end

      private

      attr_reader :current_user, :scope, :kinds, :tool_name, :arguments, :details

      def events(session)
        filtered_arguments = ::ActiveSupport::ParameterFilter.new(::API::API::LOG_FILTERS).filter(arguments)

        kinds.map do |kind|
          ::Mcp::Audit::CaptureEventService.new(
            current_user: current_user, session: session, kind: kind,
            tool_name: tool_name, arguments: filtered_arguments, **details
          ).job_attributes
        end
      end

      # @note Membership, not readability: any signed-in user can read a public project.
      def session_container
        project = scope[:project]
        return project if project && member_of?(project.team)

        namespace = scope[:namespace]
        return namespace if namespace && member_of?(namespace)

        current_user.user_preference.duo_default_namespace_with_fallback || current_user.namespace
      end

      def member_of?(source)
        source.max_member_access_for_user(current_user) >= ::Gitlab::Access::GUEST
      end
    end
  end
end
