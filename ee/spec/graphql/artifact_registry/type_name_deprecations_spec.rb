# frozen_string_literal: true

require 'spec_helper'

# Remove in 19.8 with the deprecations: https://gitlab.com/gitlab-org/gitlab/-/work_items/641083
RSpec.describe 'Artifact Central renamed GraphQL types', feature_category: :artifact_registry do
  let(:renamed) { Gitlab::Graphql::TypeNameDeprecations::ARTIFACT_CENTRAL_RENAMED_TYPES }

  it 'resolves every old type name to its new type', :aggregate_failures do
    renamed.each do |suffix|
      new_type = GitlabSchema.get_type("ArtifactCentral#{suffix}")

      expect(new_type).to be_present, "ArtifactCentral#{suffix} does not exist"
      expect(GitlabSchema.types.keys).not_to include("ArtifactRegistry#{suffix}")
      expect(GitlabSchema.get_type("ArtifactRegistry#{suffix}")).to eq(new_type)
    end
  end

  it 'validates documents that name the old types' do
    query = <<~GRAPHQL
      query($roles: [ArtifactRegistryRole!], $assignees: [UserID!]) {
        artifactCentralRoleAssignments(resourceIds: ["x"], roles: $roles, assigneeIds: $assignees) {
          nodes { __typename }
        }
        organization(id: "gid://gitlab/Organizations::Organization/1") {
          artifactCentral { ...OldRegistry }
          artifactCentralTrial { ...OldTrial }
        }
      }

      fragment OldRegistry on ArtifactRegistry { id }
      fragment OldTrial on ArtifactRegistryTrial { state }
    GRAPHQL

    expect(GitlabSchema.validate(query)).to be_empty
  end
end
