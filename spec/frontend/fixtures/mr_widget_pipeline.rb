# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'GraphQL MR widget pipeline', '(JavaScript fixtures)', type: :request, feature_category: :continuous_integration do
  include ApiHelpers
  include GraphqlHelpers
  include JavaScriptFixturesHelpers

  fixtures_path = 'graphql/merge_requests/widget/'

  let_it_be(:user) { create(:user, :with_namespace) }
  let_it_be(:project, freeze: false) { create(:project, :repository, developers: user) }

  let(:pipeline_query) do
    get_graphql_query_as_string('vue_merge_request_widget/queries/mr_widget_pipeline.query.graphql')
  end

  def post_pipeline_query(merge_request, is_post_merge: false)
    post_graphql(pipeline_query, current_user: user, variables: {
      fullPath: merge_request.target_project.full_path, iid: merge_request.iid.to_s, isPostMerge: is_post_merge
    })
  end

  context 'with a running branch pipeline' do
    let_it_be(:merge_request, freeze: false) do
      create(:merge_request, source_project: project, target_project: project, source_branch: 'feature',
        target_branch: 'master')
    end

    let_it_be(:pipeline) do
      create(:ci_pipeline, :running, project: project, ref: 'feature', sha: merge_request.diff_head_sha,
        head_pipeline_of: merge_request)
    end

    before_all do
      build_stage = create(:ci_stage, pipeline: pipeline, name: 'build', position: 1, status: 'success')
      test_stage = create(:ci_stage, pipeline: pipeline, name: 'test', position: 2, status: 'running')
      create(:ci_build, :success, name: 'compile', pipeline: pipeline, ci_stage: build_stage,
        coverage: 80.5)
      create(:ci_build, :running, name: 'rspec', pipeline: pipeline, ci_stage: test_stage, coverage: 90.5)

      create(:ci_pipeline, :success, project: project, upstream_of: pipeline)
      create(:ci_pipeline, :failed, project: project, child_of: pipeline)
    end

    it "#{fixtures_path}mr_widget_pipeline.query.graphql.json" do
      post_pipeline_query(merge_request)

      expect_graphql_errors_to_be_empty
    end
  end

  context 'with a retargeted merge request and a merge request pipeline' do
    let_it_be(:merge_request, freeze: false) do
      create(:merge_request, :with_detached_merge_request_pipeline, source_project: project,
        target_project: project, source_branch: 'markdown', target_branch: 'master', retargeted: true)
    end

    before_all do
      merge_request.update_head_pipeline
      merge_request.update_columns(retargeted: true)
    end

    it "#{fixtures_path}mr_widget_pipeline_retargeted.query.graphql.json" do
      post_pipeline_query(merge_request)

      expect_graphql_errors_to_be_empty
    end
  end

  context 'when no pipeline ran for the latest commit' do
    let_it_be(:merge_request, freeze: false) do
      branch = 'push-without-pipeline'
      project.repository.add_branch(user, branch, project.commit('master~1').id)
      create(:merge_request, source_project: project, target_project: project, source_branch: branch,
        target_branch: 'feature')
    end

    # A pipeline ran for the previous head commit, then a commit was pushed without a pipeline.
    before_all do
      create(:ci_pipeline, :success, project: project, ref: merge_request.source_branch,
        sha: merge_request.diff_head_sha, head_pipeline_of: merge_request)

      project.repository.raw_repository.write_ref("refs/heads/#{merge_request.source_branch}",
        project.commit('master').id)
      project.repository.expire_branches_cache
      merge_request.clear_memoized_shas
      merge_request.reload_diff(user)
    end

    it "#{fixtures_path}mr_widget_pipeline_missing.query.graphql.json" do
      post_pipeline_query(merge_request)

      expect_graphql_errors_to_be_empty
    end
  end

  context 'when pipelines must succeed and the merge request has no CI' do
    let_it_be(:no_ci_project) do
      create(:project, :repository, developers: user, only_allow_merge_if_pipeline_succeeds: true)
    end

    let_it_be(:merge_request) do
      create(:merge_request, source_project: no_ci_project, target_project: no_ci_project, source_branch: 'feature',
        target_branch: 'master')
    end

    it "#{fixtures_path}mr_widget_pipeline_no_ci.query.graphql.json" do
      post_pipeline_query(merge_request)

      expect_graphql_errors_to_be_empty
    end
  end

  context 'when the merge request is merged' do
    let_it_be(:merge_request) do
      create(:merge_request, :merged, source_project: project, target_project: project, source_branch: 'feature',
        target_branch: 'master', merged_commit_sha: project.commit('master').sha)
    end

    before_all do
      create(:ci_pipeline, :success, project: project, ref: 'master', sha: project.commit('master').sha)
    end

    it "#{fixtures_path}mr_widget_pipeline_post_merge.query.graphql.json" do
      post_pipeline_query(merge_request, is_post_merge: true)

      expect_graphql_errors_to_be_empty
    end
  end
end
