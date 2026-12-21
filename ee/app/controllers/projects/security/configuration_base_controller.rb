# frozen_string_literal: true

module Projects
  module Security
    class ConfigurationBaseController < Projects::ApplicationController
      include SecurityAndCompliancePermissions

      before_action :ensure_security_dashboard_feature_enabled!
      before_action :authorize_read_security_configuration!

      private

      def ensure_security_dashboard_feature_enabled!
        render_404 unless project.licensed_feature_available?(:security_dashboard)
      end

      def authorize_read_security_configuration!
        render_403 unless can?(current_user, :read_security_configuration, project)
      end
    end
  end
end
