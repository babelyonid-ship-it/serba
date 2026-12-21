# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Creating a DAST Scanner Profile', feature_category: :dynamic_application_security_testing do
  include GraphqlHelpers

  let_it_be(:project) { create(:project) }
  let_it_be(:current_user) { create(:user) }
  let_it_be(:profile_name) { FFaker::Company.catch_phrase }

  let(:dast_scanner_profile) { DastScannerProfile.find_by(project: project, name: profile_name) }

  let(:mutation_name) { :dast_scanner_profile_create }
  let(:mutation) do
    graphql_mutation(
      mutation_name,
      full_path: full_path,
      profile_name: profile_name
    )
  end

  it_behaves_like 'an on-demand scan mutation when user cannot run an on-demand scan'

  it_behaves_like 'an on-demand scan mutation when user can run an on-demand scan' do
    it_behaves_like 'authorizing granular token permissions for GraphQL',
      [:create_dast_scanner_profile, :read_on_demand_dast_scan] do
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

      context 'with create_dast_scanner_profile and read_on_demand_dast_scan' do
        let(:permissions) { [:create_dast_scanner_profile, :read_on_demand_dast_scan] }

        it 'returns the created dast_scanner_profile', :aggregate_failures do
          request

          expect_graphql_errors_to_be_empty
          expect(mutation_response['dastScannerProfile']).to include(
            'id' => dast_scanner_profile.to_global_id.to_s,
            'profileName' => profile_name
          )
        end
      end

      context 'with only create_dast_scanner_profile' do
        let(:permissions) { [:create_dast_scanner_profile] }

        it 'creates the dast_scanner_profile without returning it', :aggregate_failures do
          request

          expect_graphql_errors_to_be_empty
          expect(mutation_response['id']).to eq(dast_scanner_profile.to_global_id.to_s)
          expect(mutation_response['dastScannerProfile']).to be_nil
        end
      end
    end

    it 'returns the dast_scanner_profile id' do
      post_graphql_mutation(mutation, current_user: current_user)

      expect(mutation_response).to match a_graphql_entity_for(dast_scanner_profile)
      expect(mutation_response).to have_key('dastScannerProfile')

      profile = mutation_response['dastScannerProfile']
      expect(profile).to match a_graphql_entity_for(dast_scanner_profile)
      expect(profile['profileName']).to eq(dast_scanner_profile.name)
    end

    it 'sets default values of omitted properties' do
      post_graphql_mutation(mutation, current_user: current_user)

      aggregate_failures do
        expect(dast_scanner_profile.scan_type).to eq('passive')
        expect(dast_scanner_profile.use_ajax_spider).to be(false)
        expect(dast_scanner_profile.show_debug_messages).to be(false)
      end
    end

    context 'when dast_scanner_profile exists' do
      before do
        DastScannerProfile.create!(project: project, name: profile_name)
      end

      it 'returns errors' do
        post_graphql_mutation(mutation, current_user: current_user)

        expect(mutation_response['errors']).to include('Name has already been taken')
      end
    end
  end
end
