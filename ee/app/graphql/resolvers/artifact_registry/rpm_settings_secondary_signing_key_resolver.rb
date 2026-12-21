# frozen_string_literal: true

module Resolvers
  module ArtifactRegistry
    class RpmSettingsSecondarySigningKeyResolver < RpmSettingsSigningKeyResolver
      type ::Types::ArtifactRegistry::RpmSigningKeyType, null: true

      private

      def key_id
        presented_settings.secondary_signing_key_id
      end
    end
  end
end
