# frozen_string_literal: true

module EE
  module VersionCheckHelper
    extend ::Gitlab::Utils::Override

    override :show_version_check?
    def show_version_check?
      return false if ::Gitlab::Dedicated.feature_available?(:skip_version_check_alerts)

      super
    end
  end
end
