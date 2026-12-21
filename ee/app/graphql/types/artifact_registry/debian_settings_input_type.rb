# frozen_string_literal: true

module Types
  module ArtifactRegistry
    class DebianSettingsInputType < BaseInputObject
      graphql_name 'ArtifactCentralDebianSettingsInput'
      description 'Writable signing keys of a Debian Artifact Registry repository.'

      argument :signing_key_id, GraphQL::Types::ID, # rubocop:disable Graphql/IDType -- AR-native ID, not a GitLab global ID
        required: false,
        validates: { allow_null: false },
        experiment: { milestone: '19.7' },
        description: 'ID of the signing key that signs the repository, in Artifact Registry. Not a GitLab ' \
          'global ID. Omit `debianSettings` on a create to select the namespace default key.'

      # Null stays allowed: on an update, a null secondary key ends a key rotation.
      argument :secondary_signing_key_id, GraphQL::Types::ID, # rubocop:disable Graphql/IDType -- AR-native ID, not a GitLab global ID
        required: false,
        experiment: { milestone: '19.7' },
        description: 'ID of the second key that signs the repository during a key rotation, in Artifact ' \
          'Registry. Not a GitLab global ID. Rejected on a create. On an update, null clears it.'

      # @note An empty object is refused rather than forwarded, as in RpmSettingsInputType.
      def prepare
        to_h.tap do |settings|
          raise GraphQL::ExecutionError, 'debianSettings must carry at least one field' if settings.empty?
        end
      end
    end
  end
end
