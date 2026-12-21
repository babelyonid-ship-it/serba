# frozen_string_literal: true

module Types
  module ArtifactRegistry
    # The RPM arm of ArtifactCentralPackageDetails (see PackageDetailsType). `architectures` lives here
    # because Artifact Registry returns it only on the get package route, not on list rows.
    #
    # rubocop: disable Graphql/AuthorizeTypes -- inherited from the parent's
    # `authorize :read_artifact_central`; the cop reads only this class body
    class RpmPackageDetailsType < ::Types::ArtifactRegistry::RpmPackageType
      graphql_name 'ArtifactCentralRpmPackageDetails'
      description 'A single RPM package in an Artifact Registry repository, returned by the by-ID package read.'

      field :architectures, [GraphQL::Types::String],
        null: true,
        experiment: { milestone: '19.8' },
        description: 'Architectures of the undeleted versions of the package, ' \
          'sorted in byte order by Artifact Registry. ' \
          'Empty when the package has no undeleted versions. ' \
          '`null` when Artifact Central does not return them.'
    end
    # rubocop: enable Graphql/AuthorizeTypes
  end
end
