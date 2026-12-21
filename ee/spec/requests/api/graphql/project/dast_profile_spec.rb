# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Query.project(fullPath).dastProfile', feature_category: :dynamic_application_security_testing do
  include GraphqlHelpers

  let_it_be(:project) { create(:project, :small_repo) }
  let_it_be(:current_user) { create(:user) }
  let_it_be(:dast_profile) { create(:dast_profile, project: project, branch_name: project.default_branch) }

  let(:query) do
    fields = all_graphql_fields_for('DastProfile')

    graphql_query_for(
      :project,
      { full_path: project.full_path },
      query_graphql_field(:dast_profile, { id: global_id_of(dast_profile) }, fields)
    )
  end

  subject(:post_query) do
    post_graphql(query, current_user: current_user)
  end

  before do
    stub_licensed_features(security_on_demand_scans: true)
  end

  context 'when a user does not have access to the project' do
    it 'returns a null project' do
      post_query

      expect(graphql_data_at(:project)).to be_nil
    end
  end

  context 'when a user does not have access to the dast_profile' do
    before_all do
      project.add_guest(current_user)
    end

    it 'returns a null dast_profile' do
      post_query

      expect(graphql_data_at(:project, :dast_profile)).to be_nil
    end
  end

  context 'when a user has access to the dast_profile' do
    before_all do
      project.add_developer(current_user)
    end

    it 'returns a dast_profile' do
      post_query

      expect(graphql_data_at(:project, :dast_profile, :id)).to eq(dast_profile.to_global_id.to_s)
    end

    context 'when on demand scan licensed feature is not available' do
      before do
        stub_licensed_features(security_on_demand_scans: false)
      end

      it 'returns a null dast_profile' do
        post_query

        expect(graphql_data_at(:project, :dast_profile)).to be_nil
      end
    end
  end

  context 'when authenticated with a granular personal access token' do
    let_it_be(:pre_scan_verification) { create(:dast_pre_scan_verification, dast_profile: dast_profile) }
    let_it_be(:pre_scan_verification_step) do
      create(:dast_pre_scan_verification_step, dast_pre_scan_verification: pre_scan_verification)
    end

    let(:query) do
      graphql_query_for(
        :project,
        { full_path: project.full_path },
        query_graphql_field(:dast_profile, { id: global_id_of(dast_profile) },
          'id name branch { name exists } ' \
            'dastPreScanVerification { status valid preScanVerificationSteps { checkType success } }')
      )
    end

    let(:user) { current_user }
    let(:boundary_object) { project }
    let(:request) { post_graphql(query, token: { personal_access_token: pat }) }

    before_all do
      project.add_developer(current_user)
    end

    it_behaves_like 'authorizing granular token permissions for GraphQL', [:read_project, :read_on_demand_dast_scan]

    it_behaves_like 'denying a granular token that only authorizes the parent of a field', :read_project do
      let(:parent_data_path) { %i[project] }
      let(:field_data_path) { %i[project dast_profile] }
    end

    it_behaves_like 'authorizing granular token permissions for GraphQL with a skipped child type',
      [:read_project, :read_on_demand_dast_scan] do
      let(:skipped_data_path) { %i[project dast_profile branch name] }
    end

    it_behaves_like 'authorizing granular token permissions for GraphQL with a skipped child type',
      [:read_project, :read_on_demand_dast_scan] do
      let(:skipped_data_path) { %i[project dast_profile dast_pre_scan_verification status] }
    end

    it_behaves_like 'authorizing granular token permissions for GraphQL with a skipped child type',
      [:read_project, :read_on_demand_dast_scan] do
      let(:skipped_data_path) do
        [:project, :dast_profile, :dast_pre_scan_verification, :pre_scan_verification_steps, 0, :check_type]
      end
    end

    context 'with read_project and read_on_demand_dast_scan' do
      let(:pat) do
        create(:granular_pat, user: current_user, boundary: ::Authz::Boundary.for(project),
          permissions: [:read_project, :read_on_demand_dast_scan].map do |permission|
            ::Authz::PermissionGroups::Assignable.preferred_for_permission(permission).name
          end)
      end

      it 'returns the dast_profile with its branch and pre scan verification', :aggregate_failures do
        request

        expect_graphql_errors_to_be_empty
        expect(graphql_data_at(:project, :dast_profile, :id)).to eq(dast_profile.to_global_id.to_s)
        expect(graphql_data_at(:project, :dast_profile, :branch, :name)).to eq(project.default_branch)
        expect(graphql_data_at(:project, :dast_profile, :dast_pre_scan_verification, :pre_scan_verification_steps,
          :check_type)).to contain_exactly('CONNECTION')
      end
    end
  end
end
