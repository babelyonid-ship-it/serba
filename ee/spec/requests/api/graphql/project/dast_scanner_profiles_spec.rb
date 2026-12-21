# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Query.project(fullPath).dastScannerProfiles', feature_category: :dynamic_application_security_testing do
  include GraphqlHelpers

  let_it_be(:dast_scanner_profile) { create(:dast_scanner_profile) }
  let_it_be(:project) { dast_scanner_profile.project }
  let_it_be(:dast_scanner_profile_different_project) { create(:dast_scanner_profile) }
  let_it_be(:project_2) { dast_scanner_profile_different_project.project }
  let_it_be(:current_user) { create(:user) }

  let(:query) do
    graphql_query_for(
      'project',
      { 'fullPath' => project.full_path },
      query_graphql_field('dastScannerProfiles', {}, "nodes { #{all_graphql_fields_for('DastScannerProfile')} }")
    )
  end

  let(:response_data) do
    post_graphql(
      query,
      current_user: current_user,
      variables: {
        fullPath: project.full_path
      }
    )
    graphql_data
  end

  before do
    stub_licensed_features(security_on_demand_scans: true)
  end

  context 'when a user does not have access to the project' do
    describe 'project response' do
      subject { response_data['project'] }

      it { is_expected.to be_nil }
    end
  end

  context 'when the user can run a dast scan' do
    before_all do
      project.add_guest(current_user)
      project_2.add_guest(current_user)
    end

    describe 'dast scanner profiles' do
      subject { response_data.dig('project', 'dastScannerProfiles', 'nodes') }

      it { is_expected.to be_empty }
    end
  end

  context 'when a user has access to multiple projects' do
    before_all do
      project.add_developer(current_user)
      project_2.add_developer(current_user)
    end

    describe 'dast scanner profiles' do
      subject(:profiles) { response_data.dig('project', 'dastScannerProfiles', 'nodes') }

      it 'returns only the dast_scanner_profile for the requested project' do
        expect(profiles.length).to eq(1)
        expect(profiles.first['id']).to eq(Gitlab::GlobalId.build(dast_scanner_profile).to_s)
      end
    end
  end

  context 'when a user has access dast_scanner_profiles' do
    before_all do
      project.add_developer(current_user)
    end

    describe 'dast scanner profiles' do
      subject { response_data.dig('project', 'dastScannerProfiles', 'nodes') }

      it { is_expected.not_to be_empty }
    end

    describe 'first dast scanner profile id' do
      subject { response_data.dig('project', 'dastScannerProfiles', 'nodes').first['id'] }

      it { is_expected.to eq(dast_scanner_profile.to_global_id.to_s) }
    end
  end

  context 'when authenticated with a granular personal access token' do
    let(:user) { current_user }
    let(:boundary_object) { project }
    let(:request) { post_graphql(query, token: { personal_access_token: pat }) }
    let(:policy_configuration) do
      instance_double(Security::OrchestrationPolicyConfiguration,
        active_policy_names_with_dast_scanner_profile: Set['DAST policy'])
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
      let(:field_data_path) { %i[project dast_scanner_profiles] }
    end

    context 'with read_project and read_on_demand_dast_scan' do
      let(:pat) do
        create(:granular_pat, user: current_user, boundary: ::Authz::Boundary.for(project),
          permissions: [:read_project, :read_on_demand_dast_scan].map do |permission|
            ::Authz::PermissionGroups::Assignable.preferred_for_permission(permission).name
          end)
      end

      it 'returns the dast_scanner_profile and the referencing policies', :aggregate_failures do
        request

        expect_graphql_errors_to_be_empty
        expect(graphql_data_at(:project, :dast_scanner_profiles, :nodes, :id))
          .to contain_exactly(dast_scanner_profile.to_global_id.to_s)
        expect(graphql_data_at(:project, :dast_scanner_profiles, :nodes, :referenced_in_security_policies))
          .to contain_exactly('DAST policy')
      end
    end
  end
end
