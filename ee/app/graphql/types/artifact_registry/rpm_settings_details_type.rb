# frozen_string_literal: true

module Types
  module ArtifactRegistry
    # Holds the RPM settings fields that issue their own Artifact Registry request. graphql-ruby emits
    # a subclass as an unrelated type, so a repository from the list cannot select them: one request
    # per distinct key of every listed row fails validation rather than costing a round trip.
    #
    # rubocop: disable Graphql/AuthorizeTypes -- inherited from the parent's
    # `authorize :read_artifact_central`; the cop reads only this class body
    class RpmSettingsDetailsType < ::Types::ArtifactRegistry::RpmSettingsType
      graphql_name 'ArtifactCentralRpmSettingsDetails'
      description 'Signing keys of an RPM Artifact Central repository, with their public keys.'

      feature_category :artifact_registry

      field :signing_key, ::Types::ArtifactRegistry::RpmSigningKeyType,
        null: true,
        experiment: { milestone: '19.8' },
        resolver: ::Resolvers::ArtifactRegistry::RpmSettingsSigningKeyResolver,
        description: 'Signing key that `signingKeyId` names, read as the current user. ' \
          'Can be selected once per operation. ' \
          'Null when the ID is blank, when the key is gone, and when Artifact Central rejects the read, ' \
          'with no top-level error.'

      field :secondary_signing_key, ::Types::ArtifactRegistry::RpmSigningKeyType,
        null: true,
        experiment: { milestone: '19.8' },
        resolver: ::Resolvers::ArtifactRegistry::RpmSettingsSecondarySigningKeyResolver,
        description: 'Signing key that `secondarySigningKeyId` names, read as the current user. ' \
          'Can be selected once per operation. ' \
          'Null outside a rotation, when the key is gone, and when Artifact Central rejects the read, ' \
          'with no top-level error.'
    end
    # rubocop: enable Graphql/AuthorizeTypes
  end
end
