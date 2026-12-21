# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Query.project(fullPath).analyzerStatuses', feature_category: :security_asset_inventories do
  include GraphqlHelpers

  let_it_be(:user) { create(:user) }
  let_it_be(:project) { create(:project, developers: [user]) }
  let_it_be(:build) { create(:ci_build) }
  let(:fields) { 'source' }

  let(:query) do
    graphql_query_for(
      :project, { full_path: project.full_path },
      query_graphql_field(:analyzer_statuses, {}, fields)
    )
  end

  before do
    stub_licensed_features(security_inventory: true)
  end

  context 'when the build source maps to a named enum value' do
    let_it_be(:analyzer_status) { create(:analyzer_project_status, project: project, build: build) }
    let_it_be(:build_source) { create(:ci_build_source, job: build, source: :scan_execution_policy) }

    it 'returns the mapped enum value' do
      post_graphql(query, current_user: user)

      sources = graphql_data_at(:project, :analyzer_statuses).pluck('source')
      expect(sources).to contain_exactly('SCAN_EXECUTION_POLICY')
    end
  end

  context 'when the build source maps to yml' do
    let_it_be(:analyzer_status) { create(:analyzer_project_status, project: project, build: build) }
    let_it_be(:build_source) { create(:ci_build_source, job: build, source: :push) }

    it 'returns YML' do
      post_graphql(query, current_user: user)

      sources = graphql_data_at(:project, :analyzer_statuses).pluck('source')
      expect(sources).to contain_exactly('YML')
    end
  end

  context 'when analyzer status has no associated build' do
    let_it_be(:analyzer_status) { create(:analyzer_project_status, project: project, build: nil) }

    it 'returns nil for source' do
      post_graphql(query, current_user: user)

      sources = graphql_data_at(:project, :analyzer_statuses).pluck('source')
      expect(sources).to contain_exactly(nil)
    end
  end

  context 'when a dependency_scanning_post_processing status exists' do
    let(:fields) { 'analyzerType' }

    let_it_be(:sast_status) do
      create(:analyzer_project_status, project: project, analyzer_type: :sast, build: nil)
    end

    let_it_be(:post_processing_status) do
      create(:analyzer_project_status, :dependency_scanning_post_processing, project: project, build: nil)
    end

    it 'includes it in the response and does not error' do
      post_graphql(query, current_user: user)

      expect(graphql_errors).to be_nil
      types = graphql_data_at(:project, :analyzer_statuses).pluck('analyzerType')
      expect(types).to contain_exactly('SAST', 'DEPENDENCY_SCANNING_POST_PROCESSING')
    end
  end

  context 'when authenticated with a granular personal access token' do
    let_it_be(:project_build) { create(:ci_build, project: project) }
    let_it_be(:build_source) { create(:ci_build_source, job: project_build, source: :scan_execution_policy) }
    let_it_be(:analyzer_status) do
      create(:analyzer_project_status, project: project, analyzer_type: :sast, build: project_build)
    end

    let(:fields) { 'analyzerType' }
    let(:boundary_object) { project }
    let(:request) { post_graphql(query, token: { personal_access_token: pat }) }

    it_behaves_like 'authorizing granular token permissions for GraphQL', %i[read_project read_security_dashboard]

    it_behaves_like 'authorizing granular token permissions for GraphQL with a skipped child type',
      %i[read_project read_security_dashboard] do
      let(:skipped_data_path) { %i[project analyzer_statuses analyzer_type] }
    end

    it_behaves_like 'denying a granular token that only authorizes the parent of a field', :read_project do
      let(:parent_data_path) { %i[project] }
      let(:field_data_path) { %i[project analyzer_statuses] }
    end

    context 'when requesting the build of the status' do
      let(:fields) { 'analyzerType buildId source' }
      let(:pat) do
        create(:granular_pat, user: user, boundary: ::Authz::Boundary.for(project),
          permissions: %i[read_project read_security_dashboard].map do |permission|
            ::Authz::PermissionGroups::Assignable.preferred_for_permission(permission).name
          end)
      end

      it 'returns the build of the status without read_job', :aggregate_failures do
        request

        expect_graphql_errors_to_be_empty
        expect(graphql_data_at(:project, :analyzer_statuses)).to contain_exactly(
          'analyzerType' => 'SAST', 'buildId' => "gid://gitlab/CommitStatus/#{project_build.id}",
          'source' => 'SCAN_EXECUTION_POLICY'
        )
      end

      it 'avoids N+1 database queries', :request_store do
        post_graphql(query, token: { personal_access_token: pat })

        control = ActiveRecord::QueryRecorder.new do
          post_graphql(query, token: { personal_access_token: pat })
        end

        create(:analyzer_project_status, project: project, analyzer_type: :secret_detection,
          build: create(:ci_build, project: project))

        expect do
          post_graphql(query, token: { personal_access_token: pat })
        end.not_to exceed_query_limit(control)
      end
    end
  end
end
