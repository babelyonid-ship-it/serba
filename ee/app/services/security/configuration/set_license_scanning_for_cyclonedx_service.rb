# frozen_string_literal: true

module Security
  module Configuration
    class SetLicenseScanningForCyclonedxService
      def self.execute(namespace:, enable:)
        setting = namespace.security_setting || namespace.build_security_setting
        ServiceResponse.success(
          payload: {
            enabled: setting.set_license_scanning_for_cyclonedx!(
              enabled: enable
            ),
            errors: []
          })
      rescue StandardError => e
        ServiceResponse.error(
          message: e.message,
          payload: { enabled: nil }
        )
      end
    end
  end
end
