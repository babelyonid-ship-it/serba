# frozen_string_literal: true

module Mutations
  module ArtifactRegistry
    module DebianSigningKeys
      class Create < Base
        graphql_name 'ArtifactCentralDebianSigningKeyCreate'
        description 'Generates a Debian signing key in the Artifact Registry namespace of the organization. ' \
          'The first key of the namespace becomes its default. Returns a top-level error with `retry_after` ' \
          'in its extensions when Artifact Registry is busy generating other keys. A namespace lookup that ' \
          'fails because Artifact Registry is unavailable returns the same error without `retry_after`. ' \
          'Not available if the `artifact_registry_ui` or `artifact_registry_go_debian_rpm` feature flag ' \
          'is disabled.'

        authorize_granular_token skip_reason: :external_service_authorizes

        argument :name, GraphQL::Types::String,
          required: true,
          description: 'Name of the key, 1 to 64 characters from `a-z`, `0-9`, `-` and `_`, unique among ' \
            'the Debian keys of the namespace. Cannot be changed after creation.'

        argument :algorithm, ::Types::ArtifactRegistry::DebianSigningKeyAlgorithmEnum,
          required: false,
          validates: { allow_null: false },
          description: 'Algorithm of the key. Defaults to `RSA3072` in Artifact Registry.'

        field :signing_key, ::Types::ArtifactRegistry::DebianSigningKeyType,
          null: true,
          # Artifact Registry authorized the create before returning the key.
          skip_type_authorization: [:read_artifact_central],
          description: 'Signing key created. Null when the creation was not applied.'

        def resolve_artifact_registry(name:, algorithm: nil)
          signing_key = artifact_registry_client.create_debian_signing_key(
            slug: artifact_registry_slug, name: name, algorithm: algorithm
          )

          { signing_key: signing_key }
        end
      end
    end
  end
end
