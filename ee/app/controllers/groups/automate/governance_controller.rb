# frozen_string_literal: true

module Groups
  module Automate
    class GovernanceController < Groups::ApplicationController
      feature_category :compliance_management

      before_action :authorize_read_governance!
      before_action do
        push_frontend_feature_flag(:ai_governance_dashboard, @group, type: :beta)
        push_frontend_feature_flag(:ai_governance_mcp_server_activity, @group, type: :beta)
        push_frontend_feature_flag(:ai_governance_tool_calls, @group, type: :beta)
        push_frontend_feature_flag(:ai_governance_connected_agents_filter, @group, type: :beta)
        push_frontend_feature_flag(:ai_governance_dashboard_charts, @group, type: :beta)
        push_frontend_feature_flag(:ai_governance_skillguard_widget, @group, type: :beta)
        push_frontend_feature_flag(:ai_governance_dashboard_side_panels, @group, type: :beta)
        push_frontend_feature_flag(:ai_governance_audit_events_filters, @group, type: :beta)
        push_frontend_feature_flag(:ai_governance_tool_risk_filter, @group, type: :wip)
        push_frontend_feature_flag(:ai_governance_violations, @group.root_ancestor, type: :wip)
        push_frontend_feature_flag(:ai_governance_connected_agents, @group, type: :wip)
        push_frontend_feature_flag(:ai_governance_session_usage, @group, type: :beta)
        push_frontend_feature_flag(:ai_governance_demo_usage, @group, type: :wip)
        push_frontend_feature_flag(:ai_governance_dashboard_ga_layout, @group, type: :beta)
        push_frontend_feature_flag(:ai_governance_revoke_user_access_ui, @group, type: :wip)
        push_frontend_feature_flag(:ai_compliance_violation_detection, @group, type: :wip)
        push_frontend_feature_flag(:duo_tool_governance_messaging_surface, @group.root_ancestor, type: :wip)
      end

      def index
        @governance_permitted_tabs = page_availability.permitted_tabs
        @mcp_registry_unavailable_reason =
          ::Ai::Governance::McpRegistryAvailability.new(current_user).unavailable_reason
        @ai_audit_events_storage_enabled = group.ai_audit_events_storage_enabled
        @can_revoke_user_access = Feature.enabled?(:ai_governance_revoke_user_access_ui, group, type: :wip) &&
          can?(current_user, :update_enterprise_user, group)
        @ai_governance_enabled = !::Ai::Governance::AgentGovernance.gated_off?(group)
        @ai_governance_settings_path = ai_governance_settings_path
        @skillguard_status = skillguard_status
        @policy_store_path = policy_store_path
      end

      private

      # @note Settings > Secure holds ai_governance_enabled only while ai_governance_settings_page is on.
      #   The link is omitted when the user lacks the permission the target page requires. The page can still
      #   redirect or 404 when Duo settings are unavailable for the group.
      def ai_governance_settings_path
        if ::Ai::Governance::AgentGovernance.session_gate_enabled?(group) && group.ai_governance_setting_available?
          group_settings_secure_path(group) if can?(current_user, :admin_group, group) # rubocop:disable Gitlab/Authz/PermissionCheck -- Mirrors authorize_admin_group! in Groups::Settings::SecureController
        elsif can?(current_user, :read_usage_quotas, group)
          group_settings_gitlab_duo_configuration_index_path(group)
        end
      end

      # @note Matches the policy store's own checks, so Create policy never leads to a 404 or a read-only page.
      def policy_store_path
        root = group.root_ancestor
        return unless root.policy_store_experiment_active? && can?(current_user, :create_govern_policy, root)

        group_security_policy_store_index_path(root)
      end

      def skillguard_status
        return unless Feature.enabled?(:ai_governance_skillguard_widget, group, type: :beta)
        return unless @governance_permitted_tabs.include?(::Ai::Governance::PageAvailability::DASHBOARD)

        ::Ai::Governance::SkillguardStatus.new(group, current_user).to_h
      end

      def authorize_read_governance!
        render_404 unless page_availability.available?
      end

      def page_availability
        @page_availability ||= ::Ai::Governance::PageAvailability
          .new(group, current_user, organization: ::Current.organization)
      end
    end
  end
end
