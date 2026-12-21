# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Query.project(fullPath).pipeline(iid).dastProfile',
  feature_category: :dynamic_application_security_testing do
  include GraphqlHelpers

  let_it_be(:project) { create(:project, :repository) }
  let_it_be(:dast_profile) { create(:dast_profile, project: project) }
  let_it_be(:pipeline) { create(:ci_pipeline, :success, project: project, dast_profile: dast_profile) }
  let_it_be(:current_user) { create(:user) }

  let(:query) do
    %(
      query {
        project(fullPath: "#{project.full_path}") {
          pipeline(iid: "#{pipeline.iid}") {
            dastProfile {
             #{all_graphql_fields_for('DastProfile')}
            }
          }
        }
      }
    )
  end

  let(:dast_profile_data) { graphql_data_at(:project, :pipeline, :dast_profile) }

  subject(:post_query) { post_graphql(query, current_user: current_user) }

  context 'when feature is not licensed' do
    it 'does not return dast profile data' do
      post_query

      expect(dast_profile_data).to be_nil
    end
  end

  context 'when feature is licensed' do
    before do
      stub_licensed_features(security_on_demand_scans: true)
    end

    context 'when user is member of the project' do
      before_all do
        project.add_developer(current_user)
      end

      it 'returns the dast profile data' do
        post_query

        expect(dast_profile_data['name']).to eq(dast_profile.name)
      end

      it 'avoids N+1 queries' do
        control = ActiveRecord::QueryRecorder.new do
          post_graphql(query, current_user: current_user)
        end

        create_list(:ci_pipeline, 5, :failed, project: project, dast_profile: dast_profile)

        expect { post_query }.not_to exceed_query_limit(control)
      end
    end

    context 'when user is not member of the project' do
      it 'does not return dast profile data' do
        post_query

        expect(dast_profile_data).to be_nil
      end
    end

    context 'when feature flag is not enabled' do
      it 'returns the dast profile data' do
        post_query

        expect(dast_profile_data).to be_nil
      end
    end

    context 'when authenticated with a granular personal access token' do
      let(:user) { current_user }
      let(:boundary_object) { project }
      let(:request) { post_graphql(query, token: { personal_access_token: pat }) }

      before_all do
        project.add_developer(current_user)
      end

      it_behaves_like 'authorizing granular token permissions for GraphQL',
        [:read_project, :read_pipeline, :read_on_demand_dast_scan]

      it_behaves_like 'denying a granular token that only authorizes the parent of a field',
        [:read_project, :read_pipeline] do
        let(:parent_data_path) { %i[project pipeline] }
        let(:field_data_path) { %i[project pipeline dast_profile] }
      end

      context 'with read_project, read_pipeline and read_on_demand_dast_scan' do
        let(:pat) do
          create(:granular_pat, user: current_user, boundary: ::Authz::Boundary.for(project),
            permissions: [:read_project, :read_pipeline, :read_on_demand_dast_scan].map do |permission|
              ::Authz::PermissionGroups::Assignable.preferred_for_permission(permission).name
            end)
        end

        it 'returns the dast profile data', :aggregate_failures do
          request

          expect_graphql_errors_to_be_empty
          expect(dast_profile_data['id']).to eq(dast_profile.to_global_id.to_s)
        end
      end
    end
  end
end
