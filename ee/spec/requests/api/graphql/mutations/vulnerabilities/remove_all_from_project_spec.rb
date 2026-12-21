# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Mutation.vulnerabilitiesRemoveAllFromProject', feature_category: :vulnerability_management do
  include GraphqlHelpers

  let_it_be(:project) { create(:project, :in_group) }
  let_it_be(:current_user) { create(:user, owner_of: project) }

  let(:project_ids) { [project.to_global_id.to_s] }
  let(:mutation) do
    graphql_mutation(:vulnerabilities_remove_all_from_project, { project_ids: project_ids }, 'projects { id } errors')
  end

  before do
    stub_licensed_features(security_dashboard: true)
  end

  context 'with a granular token' do
    it_behaves_like 'authorizing granular token permissions for GraphQL', :delete_vulnerability do
      let(:user) { current_user }
      let(:boundary_object) { project }
      let(:request) { post_graphql_mutation(mutation, token: { personal_access_token: pat }) }
    end

    context 'when a project is not covered by the token' do
      let_it_be(:other_project) { create(:project, owners: current_user) }

      let(:project_ids) { [project.to_global_id.to_s, other_project.to_global_id.to_s] }

      let(:pat) do
        create(:granular_pat, user: current_user, boundary: ::Authz::Boundary.for(project),
          permissions: ::Authz::PermissionGroups::Assignable.preferred_for_permission(:delete_vulnerability).name)
      end

      it 'returns an access error and schedules no removal', :aggregate_failures do
        expect(::Vulnerabilities::RemoveAllVulnerabilitiesWorker).not_to receive(:bulk_perform_async_with_contexts)

        post_graphql_mutation(mutation, token: { personal_access_token: pat })

        expect_graphql_errors_to_include(/requires a fine-grained personal access token/)
      end
    end
  end
end
