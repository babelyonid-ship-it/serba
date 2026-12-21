# frozen_string_literal: true

module Security
  class ApplicationController < ::ApplicationController
    before_action :ensure_security_dashboard_feature_enabled!
    before_action :authorize_read_instance_security_dashboard!

    feature_category :vulnerability_management
    urgency :low

    protected

    def vulnerable
      @vulnerable ||= InstanceSecurityDashboard.new(current_user)
    end

    private

    def ensure_security_dashboard_feature_enabled!
      render_404 unless License.feature_available?(:security_dashboard)
    end

    def authorize_read_instance_security_dashboard!
      render_403 unless can?(current_user, :read_instance_security_dashboard, vulnerable)
    end
  end
end
