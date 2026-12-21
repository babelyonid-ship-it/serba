# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Updating a DAST Profile', feature_category: :dynamic_application_security_testing do
  include GraphqlHelpers

  let_it_be(:project) { create(:project, :repository) }
  let_it_be(:current_user) { create(:user) }
  let_it_be(:dast_profile) { create(:dast_profile, project: project) }

  let(:mutation_name) { :dast_profile_update }

  let(:mutation) do
    graphql_mutation(
      mutation_name,
      id: global_id_of(dast_profile),
      name: 'updated dast_profiles.name',
      branch_name: project.default_branch,
      run_after_update: true
    )
  end

  it_behaves_like 'an on-demand scan mutation when user cannot run an on-demand scan'

  it_behaves_like 'an on-demand scan mutation when user can run an on-demand scan' do
    it_behaves_like 'authorizing granular token permissions for GraphQL',
      [:update_on_demand_dast_scan, :read_on_demand_dast_scan] do
      let(:user) { current_user }
      let(:boundary_object) { project }
      let(:request) { post_graphql_mutation(mutation, token: { personal_access_token: pat }) }
    end

    context 'when authenticated with a granular personal access token' do
      let(:request) { post_graphql_mutation(mutation, token: { personal_access_token: pat }) }
      let(:pat) do
        create(:granular_pat, user: current_user, boundary: ::Authz::Boundary.for(project),
          permissions: permissions.map do |permission|
            ::Authz::PermissionGroups::Assignable.preferred_for_permission(permission).name
          end)
      end

      context 'with update_on_demand_dast_scan and read_on_demand_dast_scan' do
        let(:permissions) { [:update_on_demand_dast_scan, :read_on_demand_dast_scan] }

        it 'returns the updated dast_profile', :aggregate_failures do
          request

          expect_graphql_errors_to_be_empty
          expect(mutation_response['dastProfile']).to include(
            'id' => dast_profile.to_global_id.to_s,
            'name' => 'updated dast_profiles.name'
          )
        end
      end

      context 'with only update_on_demand_dast_scan' do
        let(:permissions) { [:update_on_demand_dast_scan] }

        it 'updates the dast_profile without returning it', :aggregate_failures do
          request

          expect_graphql_errors_to_be_empty
          expect(dast_profile.reload.name).to eq('updated dast_profiles.name')
          expect(mutation_response['dastProfile']).to be_nil
        end
      end
    end

    it 'returns a non-nil dastProfile' do
      subject

      expect(mutation_response['dastProfile']).not_to be_nil
    end

    it 'returns a non-nil pipelineUrl' do
      subject

      expect(mutation_response['pipelineUrl']).not_to be_nil
    end

    it 'updates the dast_profile' do
      expect { subject }.to change { dast_profile.reload.name }.to('updated dast_profiles.name')
    end

    context 'when updating fails' do
      it 'returns an error' do
        allow_next_instance_of(::AppSec::Dast::Profiles::UpdateService) do |service|
          allow(service).to receive(:execute).and_return(
            ServiceResponse.error(message: 'Profile failed to update')
          )
        end

        subject

        expect(mutation_response['errors']).to include('Profile failed to update')
      end
    end
  end
end
