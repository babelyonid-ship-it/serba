# frozen_string_literal: true

module Ai
  module Governance
    module AgentGovernance
      # Whether AI Governance is on for a project, group, or namespace. Gates external agent
      # session capture and MCP tool call auditing.
      # A personal namespace on GitLab.com has no group to turn AI Governance on.
      #
      # @param container [Project, Group, Namespace] the container whose setting is read
      # @return [Boolean]
      def self.enabled_for?(container)
        return false if ::Gitlab::Saas.feature_available?(:gitlab_com_subscriptions) &&
          !container.root_ancestor.group_namespace?

        container.ai_governance_enabled
      end

      def self.session_gate_enabled?(container)
        ::Feature.enabled?(:ai_governance_session_gate, container.root_ancestor)
      end

      # @note The gate is on and the setting is off, so AI Governance data is hidden.
      # @param container [Project, Group, Namespace] the container whose setting is read
      # @return [Boolean]
      def self.gated_off?(container)
        session_gate_enabled?(container) && !enabled_for?(container)
      end

      # @note With ai_governance_session_gate off, the project policy gates writes on the top-level
      #   group's duo_external_agents_enabled, so this returns that setting.
      def self.external_agents_captured?(project)
        return project.root_ancestor.duo_external_agents_enabled unless session_gate_enabled?(project)

        ::AuditEvents::AiAuditEvents::Settings.captured?(project, source: :claude_code_glab)
      end

      # @note Decides whether to answer 404 "turned off" rather than the usual 403. Only users who can read
      #   the project's governance setting are told. With ai_governance_session_gate off, sessions are gated
      #   on duo_external_agents_enabled, so nothing is reported.
      def self.report_disabled_to?(user, project)
        session_gate_enabled?(project) &&
          !external_agents_captured?(project) &&
          Ability.allowed?(user, :read_ai_agent_governance, project)
      end
    end
  end
end
