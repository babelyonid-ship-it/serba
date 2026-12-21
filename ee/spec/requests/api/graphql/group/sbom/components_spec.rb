# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Query.group(fullPath).components', feature_category: :dependency_management do
  include GraphqlHelpers

  let_it_be(:group) { create(:group) }
  let_it_be(:project) { create(:project, group: group) }
  let_it_be(:user) { create(:user, developer_of: group) }
  let_it_be(:sbom_component) { create(:sbom_component) }
  let_it_be(:occurrence) { create(:sbom_occurrence, project: project, component: sbom_component) }

  let(:query) do
    graphql_query_for(:group, { full_path: group.full_path },
      query_graphql_field(:components, { name: sbom_component.name }, 'id name'))
  end

  let(:boundary_object) { group }
  let(:request) { post_graphql(query, token: { personal_access_token: pat }) }

  before do
    stub_licensed_features(dependency_scanning: true, security_dashboard: true)
  end

  it_behaves_like 'authorizing granular token permissions for GraphQL', %i[read_group read_dependency]

  it_behaves_like 'authorizing granular token permissions for GraphQL with a skipped child type',
    %i[read_group read_dependency] do
    let(:skipped_data_path) { %i[group components name] }
  end

  it_behaves_like 'denying a granular token that only authorizes the parent of a field', :read_group do
    let(:parent_data_path) { %i[group] }
    let(:field_data_path) { %i[group components] }
  end

  context 'with read_group and read_dependency' do
    let(:pat) do
      create(:granular_pat, user: user, boundary: ::Authz::Boundary.for(group),
        permissions: %i[read_group read_dependency].map do |permission|
          ::Authz::PermissionGroups::Assignable.preferred_for_permission(permission).name
        end)
    end

    it 'returns the components of the group', :aggregate_failures do
      request

      expect_graphql_errors_to_be_empty
      expect(graphql_data_at(:group, :components).pluck('id')).to contain_exactly(sbom_component.to_gid.to_s)
    end
  end
end
