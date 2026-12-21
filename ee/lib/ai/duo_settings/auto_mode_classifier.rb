# frozen_string_literal: true

module Ai
  module DuoSettings
    # The beta setting for the auto mode tool-approval classifier, set in the
    # experimental and beta features settings of the top-level group. GitLab.com only.
    module AutoModeClassifier
      # @note While the flag is off, the setting is hidden and ignored.
      def self.available?(user)
        ::Feature.enabled?(:duo_auto_mode_classifier, user)
      end
    end
  end
end
