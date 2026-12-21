# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Query.project(fullPath).securityScanners', feature_category: :vulnerability_management do
  include GraphqlHelpers

  let_it_be(:project) { create(:project) }
  let_it_be(:current_user) { create(:user, developer_of: project) }

  let(:query) do
    graphql_query_for(
      :project,
      { full_path: project.full_path },
      query_graphql_field(:security_scanners, {}, 'available')
    )
  end

  before do
    stub_licensed_features(sast: true, dast: true)
  end

  context 'when authenticated with a granular personal access token' do
    it_behaves_like 'authorizing granular token permissions for GraphQL with a skipped child type', :read_project do
      let(:user) { current_user }
      let(:boundary_object) { project }
      let(:request) { post_graphql(query, token: { personal_access_token: pat }) }
      let(:skipped_data_path) { %i[project security_scanners available] }
    end

    context 'with read_project' do
      let(:pat) do
        create(:granular_pat, user: current_user, boundary: ::Authz::Boundary.for(project),
          permissions: [::Authz::PermissionGroups::Assignable.preferred_for_permission(:read_project).name])
      end

      it 'returns the available scanners', :aggregate_failures do
        post_graphql(query, token: { personal_access_token: pat })

        expect_graphql_errors_to_be_empty
        expect(graphql_data_at(:project, :security_scanners, :available)).to include('SAST', 'DAST')
      end
    end
  end
end
