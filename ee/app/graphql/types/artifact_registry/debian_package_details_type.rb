# frozen_string_literal: true

module Types
  module ArtifactRegistry
    # The Debian arm of ArtifactCentralPackageDetails (see PackageDetailsType); adds no field, keeps symmetry.
    #
    # rubocop: disable Graphql/AuthorizeTypes -- inherited from the parent's
    # `authorize :read_artifact_central`; the cop reads only this class body
    class DebianPackageDetailsType < ::Types::ArtifactRegistry::DebianPackageType
      graphql_name 'ArtifactCentralDebianPackageDetails'
      description 'Single Debian package in an Artifact Registry repository, returned by the by-ID package read.'
    end
    # rubocop: enable Graphql/AuthorizeTypes
  end
end
