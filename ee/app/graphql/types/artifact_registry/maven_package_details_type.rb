# frozen_string_literal: true

module Types
  module ArtifactRegistry
    # The Maven arm of ArtifactCentralPackageDetails (see PackageDetailsType).
    #
    # rubocop: disable Graphql/AuthorizeTypes -- inherited from the parent's
    # `authorize :read_artifact_central`; the cop reads only this class body
    class MavenPackageDetailsType < ::Types::ArtifactRegistry::MavenPackageType
      graphql_name 'ArtifactCentralMavenPackageDetails'
      description 'A single Maven package in an Artifact Central repository, returned by the by-ID package read.'

      include ::ArtifactRegistry::ExposesVersionSelection

      field :matching_versions_count,
        ::Types::ArtifactRegistry::ListCountType,
        null: true,
        resolver: ::Resolvers::ArtifactRegistry::MatchingVersionsCountResolver,
        experiment: { milestone: '19.7' },
        description: 'Number of versions of the package that match the filters, counted up to 1,000. ' \
          'Can be selected once per operation. ' \
          'Returns `null` when Artifact Central cannot answer, on any failed read, including from an ' \
          'Artifact Central without the count route.'

      exposes_version_selection milestone: '19.7'
    end
    # rubocop: enable Graphql/AuthorizeTypes
  end
end
