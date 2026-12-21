# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Query.project(fullPath).dastSiteProfile', feature_category: :dynamic_application_security_testing do
  include GraphqlHelpers

  let_it_be(:dast_site_profile) { create(:dast_site_profile, :with_dast_site_validation) }
  let_it_be(:project) { dast_site_profile.project }
  let_it_be(:current_user) { create(:user) }

  let(:query) do
    %(
      query project($fullPath: ID!, $id: DastSiteProfileID!) {
        project(fullPath: $fullPath) {
          dastSiteProfile(id: $id) { #{all_graphql_fields_for('DastSiteProfile')} }
        }
      }
    )
  end

  let(:project_response) { subject['project'] }
  let(:dast_site_profile_response) { project_response['dastSiteProfile'] }

  subject do
    post_graphql(
      query,
      current_user: current_user,
      variables: {
        fullPath: project.full_path,
        id: dast_site_profile.to_global_id.to_s
      }
    )
    graphql_data
  end

  before do
    stub_licensed_features(security_on_demand_scans: true)
  end

  context 'when a user does not have access to the project' do
    it 'returns a null project' do
      expect(project_response).to be_nil
    end
  end

  context 'when a user does not have access to dast_site_profiles' do
    it 'returns a null dast_site_profile' do
      project.add_guest(current_user)

      expect(dast_site_profile_response).to be_nil
    end
  end

  context 'when a user has access to dast_site_profiles' do
    before_all do
      project.add_developer(current_user)
    end

    it 'returns a dast_site_profile' do
      expect(dast_site_profile_response['id']).to eq(dast_site_profile.to_global_id.to_s)
    end

    context 'when the wrong type of global id is supplied' do
      it 'returns a null dast_site_profile' do
        post_graphql(
          query,
          current_user: current_user,
          variables: {
            fullPath: project.full_path,
            id: project.to_global_id.to_s
          }
        )

        expected_message = 'Variable $id of type DastSiteProfileID! was provided invalid value'

        expect(graphql_errors[0]).to include('message' => expected_message)
      end
    end

    context 'when on demand scan licensed feature is not available' do
      it 'returns a null dast_site_profile' do
        stub_licensed_features(security_on_demand_scans: false)

        expect(dast_site_profile_response).to be_nil
      end
    end

    context 'when there is no associated dast_site_validation' do
      it 'returns a none validation status' do
        dast_site_profile.dast_site_validation.destroy!

        expect(dast_site_profile_response['validationStatus']).to eq('NONE')
      end
    end
  end

  context 'when authenticated with a granular personal access token' do
    let(:user) { current_user }
    let(:boundary_object) { project }
    let(:variables) { { fullPath: project.full_path, id: dast_site_profile.to_global_id.to_s } }
    let(:request) { post_graphql(query, variables: variables, token: { personal_access_token: pat }) }
    let(:policy_configuration) do
      instance_double(Security::OrchestrationPolicyConfiguration,
        active_policy_names_with_dast_site_profile: Set['DAST policy'])
    end

    before_all do
      project.add_developer(current_user)
    end

    before do
      allow_next_found_instance_of(Project) do |found_project|
        allow(found_project).to receive(:all_security_orchestration_policy_configurations)
          .and_return([policy_configuration])
      end
    end

    it_behaves_like 'authorizing granular token permissions for GraphQL', [:read_project, :read_on_demand_dast_scan]

    it_behaves_like 'denying a granular token that only authorizes the parent of a field', :read_project do
      let(:parent_data_path) { %i[project] }
      let(:field_data_path) { %i[project dast_site_profile] }
    end

    it_behaves_like 'authorizing granular token permissions for GraphQL with a skipped child type',
      [:read_project, :read_on_demand_dast_scan] do
      let(:skipped_data_path) { %i[project dast_site_profile auth username] }
    end

    it_behaves_like 'authorizing granular token permissions for GraphQL with a skipped child type',
      [:read_project, :read_on_demand_dast_scan] do
      let(:skipped_data_path) { %i[project dast_site_profile user_permissions create_on_demand_dast_scan] }
    end

    context 'with read_project and read_on_demand_dast_scan' do
      let(:pat) do
        create(:granular_pat, user: current_user, boundary: ::Authz::Boundary.for(project),
          permissions: [:read_project, :read_on_demand_dast_scan].map do |permission|
            ::Authz::PermissionGroups::Assignable.preferred_for_permission(permission).name
          end)
      end

      it 'returns the dast_site_profile with its authentication and the referencing policies', :aggregate_failures do
        request

        expect_graphql_errors_to_be_empty
        expect(graphql_data_at(:project, :dast_site_profile, :id)).to eq(dast_site_profile.to_global_id.to_s)
        expect(graphql_data_at(:project, :dast_site_profile, :auth, :username)).to eq(dast_site_profile.auth_username)
        expect(graphql_data_at(:project, :dast_site_profile, :user_permissions, :create_on_demand_dast_scan))
          .to be(true)
        expect(graphql_data_at(:project, :dast_site_profile, :referenced_in_security_policies))
          .to contain_exactly('DAST policy')
      end
    end
  end
end
