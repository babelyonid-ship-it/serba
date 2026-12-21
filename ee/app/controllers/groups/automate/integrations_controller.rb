# frozen_string_literal: true

module Groups
  module Automate
    class IntegrationsController < Groups::ApplicationController
      feature_category :ai_governance

      before_action :authorize_read_integrations!
      before_action :authorize_compliance_api_integration!, only: :anthropic_compliance
      before_action :authorize_update_integration!, only: :anthropic_compliance
      before_action :authorize_claude_integration!, only: [:claude, :claude_setup, :claude_edit]
      before_action :authorize_update_claude_integration!, only: [:claude_setup, :claude_edit]

      helper_method :page_availability

      def index
        @audit_events_path = audit_log_tab_path
      end

      def anthropic_compliance; end

      def claude; end

      # @note Only the Claude page passes `from=claude`; any other visit returns to the Integrations page.
      def claude_setup
        @claude_path = group_automate_integrations_claude_path(group)
        @return_path = params.permit(:from)[:from] == 'claude' ? @claude_path : group_automate_integrations_path(group)
      end

      def claude_edit; end

      private

      def page_availability
        @page_availability ||= ::Ai::Governance::Integrations::PageAvailability.new(group, current_user)
      end

      def authorize_read_integrations!
        render_404 unless page_availability.available?
      end

      # @note The Integrations page also opens for Claude, so the key page checks its own card's permission.
      def authorize_compliance_api_integration!
        render_404 unless page_availability.compliance_api?
      end

      def authorize_claude_integration!
        render_404 unless page_availability.claude?
      end

      def authorize_update_claude_integration!
        render_404 unless can?(current_user, :update_ai_connector_installation, group)
      end

      def authorize_update_integration!
        render_404 unless can?(current_user, :update_anthropic_compliance_integration, group)
      end

      # @note The audit log tab needs read_agent_artifacts, which the integration abilities do not cover.
      def audit_log_tab_path
        tab = ::Ai::Governance::PageAvailability::AGENT_ARTIFACTS
        return '' unless ::Ai::Governance::PageAvailability.new(group, current_user).permitted_tabs.include?(tab)

        group_automate_governance_path(group, tab: tab)
      end
    end
  end
end
