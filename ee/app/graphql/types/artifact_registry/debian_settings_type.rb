# frozen_string_literal: true

module Types
  module ArtifactRegistry
    class DebianSettingsType < BaseObject
      graphql_name 'ArtifactCentralDebianSettings'
      description 'Signing keys of a Debian Artifact Registry repository.'

      authorize :read_artifact_central

      # Reachable only through the repository field, which authorizes against the organization.
      authorize_granular_token skip_reason: :parent_authorizes

      field :signing_key_id, GraphQL::Types::ID,
        null: true,
        experiment: { milestone: '19.7' },
        description: 'ID of the signing key that signs the repository, in Artifact Registry. Not a GitLab ' \
          'global ID.'

      field :signing_key_fingerprint, GraphQL::Types::String, # rubocop:disable GraphQL/ExtractType -- flat shape mirrors the Artifact Registry settings contract
        null: true,
        experiment: { milestone: '19.7' },
        description: 'OpenPGP v4 fingerprint of the signing key.'

      field :secondary_signing_key_id, GraphQL::Types::ID,
        null: true,
        experiment: { milestone: '19.7' },
        description: 'ID of the second key that signs the repository during a key rotation, in Artifact ' \
          'Registry. Not a GitLab global ID. Null outside a rotation.'

      field :secondary_signing_key_fingerprint, GraphQL::Types::String, # rubocop:disable GraphQL/ExtractType -- flat shape mirrors the Artifact Registry settings contract
        null: true,
        experiment: { milestone: '19.7' },
        description: 'OpenPGP v4 fingerprint of the secondary signing key. Null outside a rotation.'
    end
  end
end
