# frozen_string_literal: true

module Gitlab
  module Graphql
    module TypeNameDeprecations
      # Contains the deprecations in place.
      # Example:
      #
      #   DEPRECATIONS = [
      #     Gitlab::Graphql::DeprecationsBase::NameDeprecation.new(
      #       old_name: 'RunnerMembershipFilter', new_name: 'CiRunnerMembershipFilter', milestone: '15.4'
      #     )
      #   ].freeze
      #
      # Types renamed from ArtifactRegistry* to ArtifactCentral*, so documents from the previous
      # version keep validating during a deploy. The empty suffix is the root type, ArtifactRegistry.
      # Remove in 19.8: https://gitlab.com/gitlab-org/gitlab/-/work_items/641083
      ARTIFACT_CENTRAL_RENAMED_TYPES = ['', *%w[
        AssignableUser AssignableUserConnection AssignableUserEdge AssignedRole CurrentUserAccess
        DebianPackage DebianPackageDetails DebianSettings DebianSettingsInput DebianSigningKey
        DebianSigningKeyAlgorithm DebianSigningKeyConnection DebianSigningKeyEdge GoPackage GoPackageDetails
        HealthStatus Image ImageConnection ImageEdge ListCount Manifest ManifestAnnotation ManifestConnection
        ManifestDetails ManifestEdge ManifestPlatform ManifestSelection ManifestSort MavenPackage
        MavenPackageDetails MavenVersionFile NamespacePermissions NamespaceStatistics NpmDistTag
        NpmDistTagConnection NpmDistTagEdge NpmPackage NpmPackageDetails NpmVersionFile Package
        PackageConnection PackageDetails PackageEdge RemoteCredentialsInput RemoteSettings
        RemoteSettingsInput Repository RepositoryConnection RepositoryDetails RepositoryEdge RepositoryFormat
        RepositoryKind RepositoryPermissions RepositorySort RepositoryStatistics RepositoryVisibility Role
        RoleAssignment RoleAssignmentConnection RoleAssignmentEdge RoleAssignmentInput
        RoleAssignmentPermissions RoleRevocationInput RpmPackage RpmPackageDetails RpmSettings
        RpmSettingsInput RpmSigningKey RpmSigningKeyAlgorithm RpmSigningKeyConnection RpmSigningKeyEdge Trial
        TrialCredits TrialNotEligibleReason TrialOffer TrialState UpstreamRepositoryAssociation
        UpstreamRepositoryKind UpstreamRepositorySummary UpstreamRepositorySummarySettings Version
        VersionConnection VersionDetails VersionEdge VersionFile VersionFileConnection VersionFileEdge
        VersionSelection VersionSort VersionStatistics
      ]].freeze

      DEPRECATIONS = ARTIFACT_CENTRAL_RENAMED_TYPES.map do |suffix|
        Gitlab::Graphql::DeprecationsBase::NameDeprecation.new(
          old_name: "ArtifactRegistry#{suffix}", new_name: "ArtifactCentral#{suffix}", milestone: '19.7'
        )
      end.freeze

      def self.map_graphql_name(name)
        name
      end

      include Gitlab::Graphql::DeprecationsBase
    end
  end
end
