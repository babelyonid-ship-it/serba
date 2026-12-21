# frozen_string_literal: true

module Ai
  module Governance
    # The cascading settings under Enable AI Governance. Each one only takes effect
    # while `ai_governance_enabled` is also on.
    module SubSettings
      SETTINGS = %i[
        ai_governance_dap_dashboard_enabled
        ai_governance_external_agents_dashboard_enabled
        ai_governance_mcp_auditing_enabled
      ].freeze

      SETTINGS_BY_SOURCE = {
        gitlab_duo: :ai_governance_dap_dashboard_enabled,
        claude_code_glab: :ai_governance_external_agents_dashboard_enabled,
        claude_code_compliance_api: :ai_governance_external_agents_dashboard_enabled,
        mcp: :ai_governance_mcp_auditing_enabled
      }.freeze

      # Turning one of these off stops capture for its sources, not only storage.
      CAPTURE_SETTINGS = %i[ai_governance_external_agents_dashboard_enabled].freeze

      LOCKS = SETTINGS.map { |setting| :"lock_#{setting}" }.freeze

      SETTINGS_WITH_LOCKS = SETTINGS.zip(LOCKS).flatten.freeze

      def self.setting_for(source)
        SETTINGS_BY_SOURCE[source&.to_sym]
      end
    end
  end
end
