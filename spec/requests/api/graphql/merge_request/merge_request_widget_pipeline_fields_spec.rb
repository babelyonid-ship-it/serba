# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Query.project.mergeRequest pipeline fields for the merge request widget', feature_category: :continuous_integration do
  include GraphqlHelpers

  let_it_be_with_reload(:project) { create(:project, :public, :repository) }
  let_it_be(:developer) { create(:user, developer_of: project) }

  let(:user) { developer }
  let(:boundary_object) { project }

  def merge_request_query(merge_request, fields)
    graphql_query_for(:project, { full_path: project.full_path },
      query_graphql_field(:merge_request, { iid: merge_request.iid.to_s }, "id #{fields}"))
  end

  describe 'mergePipeline' do
    let_it_be(:merged_commit_sha) { project.commit('master').sha }
    let_it_be(:merge_request) do
      create(:merge_request, :skip_diff_creation, :merged, source_project: project,
        source_branch: 'feature', target_branch: 'master',
        merged_commit_sha: merged_commit_sha)
    end

    let_it_be(:scheduled_pipeline) do
      create(:ci_pipeline, :success, source: :schedule, project: project, ref: 'master', sha: merged_commit_sha)
    end

    let_it_be(:push_pipeline) do
      create(:ci_pipeline, :success, source: :push, project: project, ref: 'master', sha: merged_commit_sha)
    end

    let(:query) { merge_request_query(merge_request, 'mergePipeline { id }') }
    let(:request) { post_graphql(query, token: { personal_access_token: pat }) }

    before_all do
      create(:ci_pipeline, :success, source: :web, project: project, ref: 'master', sha: merged_commit_sha)
    end

    it 'returns the first unscheduled pipeline, skipping an older scheduled one' do
      post_graphql(query, current_user: user)

      expect(graphql_data_at(:project, :merge_request, :merge_pipeline, :id)).to eq(push_pipeline.to_global_id.to_s)
    end

    context 'when the merge request is not merged but its merged commit SHA has a pipeline on the target branch' do
      let_it_be(:open_merge_request) do
        create(:merge_request, :skip_diff_creation, source_project: project,
          source_branch: 'markdown', target_branch: 'master',
          merged_commit_sha: merged_commit_sha)
      end

      let(:query) { merge_request_query(open_merge_request, 'mergePipeline { id }') }

      it 'returns null' do
        post_graphql(query, current_user: user)

        expect(graphql_data_at(:project, :merge_request, :merge_pipeline)).to be_nil
      end
    end

    context 'when the user cannot read pipelines' do
      let_it_be(:user) { create(:user) }

      before do
        project.project_feature.update!(builds_access_level: ProjectFeature::PRIVATE)
      end

      it 'returns the merge request without the pipeline', :aggregate_failures do
        post_graphql(query, current_user: user)

        expect(graphql_data_at(:project, :merge_request, :id)).to be_present
        expect(graphql_data_at(:project, :merge_request, :merge_pipeline)).to be_nil
      end
    end

    context 'when requested for more than one merge request' do
      let(:query) do
        graphql_query_for(:project, { full_path: project.full_path },
          query_graphql_field(:merge_requests, {}, 'nodes { mergePipeline { id } }'))
      end

      before_all do
        create(:merge_request, :merged, source_project: project, source_branch: 'markdown', target_branch: 'master')
      end

      it 'returns an error' do
        post_graphql(query, current_user: user)

        expect_graphql_errors_to_include('"mergePipeline" field can be requested only for 1 MergeRequest(s) at a time.')
      end
    end

    it_behaves_like 'authorizing granular token permissions for GraphQL',
      [:read_project, :read_merge_request, :read_pipeline]
  end
end
