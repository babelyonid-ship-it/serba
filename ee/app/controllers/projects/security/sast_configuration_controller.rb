# frozen_string_literal: true

module Projects
  module Security
    class SastConfigurationController < ConfigurationBaseController
      feature_category :static_application_security_testing
      urgency :low

      def show; end
    end
  end
end
