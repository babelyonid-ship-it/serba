# frozen_string_literal: true

module Groups
  module Security
    class DependencyFirewallController < Groups::ApplicationController
      before_action :authorize_read_dependency_firewall_page!

      feature_category :dependency_firewall
      urgency :low

      def show
        render :entry_page unless dashboard_accessible?
      end

      private

      def authorize_read_dependency_firewall_page!
        allowed = if dashboard_accessible?
                    can?(current_user, :read_security_orchestration_policies, group)
                  else
                    can?(current_user, :read_dependency_firewall, group)
                  end

        render_404 unless allowed
      end

      def dashboard_accessible?
        ::Security::DependencyFirewall::Availability.accessible_for?(group)
      end
      strong_memoize_attr :dashboard_accessible?
    end
  end
end
