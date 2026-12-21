# frozen_string_literal: true

module Mutations
  module ArtifactRegistry
    module DebianSigningKeys
      class SetDefault < Base
        graphql_name 'ArtifactCentralDebianSigningKeySetDefault'
        description 'Makes a Debian signing key the default of the Artifact Registry namespace of the ' \
          'organization. The previous default stops being the default. Repositories keep the keys they ' \
          'selected. Not available if the `artifact_registry_ui` or `artifact_registry_go_debian_rpm` ' \
          'feature flag is disabled.'

        authorize_granular_token skip_reason: :external_service_authorizes

        argument :id, GraphQL::Types::ID, # rubocop:disable Graphql/IDType -- AR-native ID, not a GitLab global ID
          required: true,
          description: 'ID of the signing key in Artifact Registry. Not a GitLab global ID.'

        field :signing_key, ::Types::ArtifactRegistry::DebianSigningKeyType,
          null: true,
          # Artifact Registry authorized the change before returning the key.
          skip_type_authorization: [:read_artifact_central],
          description: 'Signing key, now the default. Null when the change was not applied.'

        def resolve_artifact_registry(id:)
          signing_key = artifact_registry_client.set_default_debian_signing_key(slug: artifact_registry_slug, id: id)

          { signing_key: signing_key }
        end
      end
    end
  end
end
