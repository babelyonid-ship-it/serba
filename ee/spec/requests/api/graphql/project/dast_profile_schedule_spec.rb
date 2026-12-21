# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Query.project(fullPath).dastProfiles.dastProfileSchedule',
  feature_category: :dynamic_application_security_testing do
  include GraphqlHelpers
  let_it_be(:plan_limits) { create(:plan_limits, :default_plan) }
  let_it_be(:project) { create(:project, :repository) }
  let_it_be(:current_user) { create(:user) }
  let_it_be(:dast_profile) { create(:dast_profile, project: project, branch_name: project.default_branch) }
  let_it_be(:dast_profile_schedule) { create(:dast_profile_schedule, project: project, dast_profile: dast_profile, owner: current_user) }
  let(:project_data) { graphql_data_at(:project) }
  let(:dast_profile_data) { graphql_data_at(:project, :dast_profiles, :edges) }

  let(:query) do
    %(
      query {
        project(fullPath: "#{project.full_path}") {
          dastProfiles {
            edges {
              node {
                  dastProfileSchedule { #{all_graphql_fields_for('DastProfileSchedule')} }
              }
            }
          }
        }
      }
    )
  end

  def run_query(query)
    run_with_clean_state(
      query,
      context: { current_user: current_user },
      variables: {}
    )
  end

  subject(:post_query) { post_graphql(query, current_user: current_user) }

  before do
    stub_licensed_features(security_on_demand_scans: true)
  end

  context 'when a user does not have access to the project' do
    it 'returns a null project' do
      post_query

      expect(project_data).to be_nil
    end
  end

  context 'when a user does not have access to dast_profile' do
    before_all do
      project.add_guest(current_user)
    end

    it 'returns an empty dast_profile' do
      post_query

      expect(dast_profile_data).to be_empty
    end
  end

  context 'when a user has access to dast_profile_schedule' do
    before do
      project.add_developer(current_user)
    end

    it 'returns a dast_profile_schedule' do
      post_query

      expect(dast_profile_data[0].dig('node', 'dastProfileSchedule', 'ownerValid')).to be(true)
    end

    it_behaves_like 'query dastProfiles.dastProfileSchedule shared examples', :avoids_n_plus_1_queries
  end

  context 'when authenticated with a granular personal access token' do
    let(:user) { current_user }
    let(:boundary_object) { project }
    let(:request) { post_graphql(query, token: { personal_access_token: pat }) }

    before_all do
      project.add_developer(current_user)
    end

    it_behaves_like 'authorizing granular token permissions for GraphQL with a skipped child type',
      [:read_project, :read_on_demand_dast_scan] do
      let(:skipped_data_path) { [:project, :dast_profiles, :edges, 0, :node, :dast_profile_schedule, :timezone] }
    end

    it_behaves_like 'authorizing granular token permissions for GraphQL with a skipped child type',
      [:read_project, :read_on_demand_dast_scan] do
      let(:skipped_data_path) do
        [:project, :dast_profiles, :edges, 0, :node, :dast_profile_schedule, :cadence, :unit]
      end
    end

    context 'with read_project and read_on_demand_dast_scan' do
      let(:pat) do
        create(:granular_pat, user: current_user, boundary: ::Authz::Boundary.for(project),
          permissions: [:read_project, :read_on_demand_dast_scan].map do |permission|
            ::Authz::PermissionGroups::Assignable.preferred_for_permission(permission).name
          end)
      end

      it 'returns the dast_profile_schedule and its cadence', :aggregate_failures do
        request

        expect_graphql_errors_to_be_empty
        expect(dast_profile_data[0].dig('node', 'dastProfileSchedule', 'id'))
          .to eq(dast_profile_schedule.to_global_id.to_s)
        expect(dast_profile_data[0].dig('node', 'dastProfileSchedule', 'cadence'))
          .to eq('unit' => dast_profile_schedule.cadence[:unit].upcase, 'duration' => dast_profile_schedule.cadence[:duration])
      end
    end
  end
end
