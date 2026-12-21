# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Projects::RefsController, feature_category: :source_code_management do
  let_it_be(:user) { create(:user) }
  let_it_be(:project) { create(:project, :repository, developers: user) }

  describe 'GET /:namespace_id/:project_id/-/refs/switch' do
    before do
      sign_in(user)
    end

    context 'with normal parameters' do
      using RSpec::Parameterized::TableSyntax

      let(:id) { 'master' }
      let(:id_and_path) { "#{id}/#{path}" }

      let(:params) do
        { destination: destination, id: id, ref_type: ref_type, path: path }
      end

      subject(:request) { get switch_project_refs_path(project), params: params }

      where(:destination, :ref_type, :path, :redirected_to) do
        'tree'           | nil     | nil       | lazy { project_tree_path(project, id) }
        'tree'           | 'heads' | nil       | lazy { project_tree_path(project, id) }
        'tree'           | nil     | 'foo/bar' | lazy { project_tree_path(project, id_and_path) }
        'blob'           | nil     | nil       | lazy { project_blob_path(project, id) }
        'blob'           | 'heads' | nil       | lazy { project_blob_path(project, id) }
        'blob'           | nil     | 'foo/bar' | lazy { project_blob_path(project, id_and_path) }
        'graph'          | nil     | nil       | lazy { project_network_path(project, id, ref_type: 'heads') }
        'graph'          | 'heads' | nil       | lazy { project_network_path(project, id, ref_type: 'heads') }
        'graph'          | nil     | 'foo/bar' | lazy { project_network_path(project, id_and_path, ref_type: 'heads') }
        'graphs'         | nil     | nil       | lazy { project_graph_path(project, id, ref_type: 'heads') }
        'graphs'         | 'heads' | nil       | lazy { project_graph_path(project, id, ref_type: 'heads') }
        'graphs'         | nil     | 'foo/bar' | lazy { project_graph_path(project, id_and_path, ref_type: 'heads') }
        'find_file'      | nil     | nil       | lazy { project_find_file_path(project, id) }
        'find_file'      | 'heads' | nil       | lazy { project_find_file_path(project, id) }
        'find_file'      | nil     | 'foo/bar' | lazy { project_find_file_path(project, id_and_path) }
        'graphs_commits' | nil     | nil       | lazy { commits_project_graph_path(project, id) }
        'graphs_commits' | 'heads' | nil       | lazy { commits_project_graph_path(project, id) }
        'graphs_commits' | nil     | 'foo/bar' | lazy { commits_project_graph_path(project, id_and_path) }
        'badges'         | nil     | nil       | lazy { project_settings_ci_cd_path(project, ref: id) }
        'badges'         | 'heads' | nil       | lazy { project_settings_ci_cd_path(project, ref: id) }
        'badges'         | nil     | 'foo/bar' | lazy { project_settings_ci_cd_path(project, ref: id_and_path) }
        'commits'        | nil     | nil       | lazy { project_commits_path(project, id, ref_type: 'heads') }
        'commits'        | 'heads' | nil       | lazy { project_commits_path(project, id, ref_type: 'heads') }
        'commits'        | nil     | 'foo/bar' | lazy { project_commits_path(project, id_and_path, ref_type: 'heads') }
        nil              | nil     | nil       | lazy { project_commits_path(project, id, ref_type: 'heads') }
        nil              | 'heads' | nil       | lazy { project_commits_path(project, id, ref_type: 'heads') }
        nil              | nil     | 'foo/bar' | lazy { project_commits_path(project, id_and_path, ref_type: 'heads') }
      end

      with_them do
        it 'redirects to destination' do
          expect(request).to redirect_to(redirected_to)
        end
      end
    end

    context 'with bad path parameter' do
      it 'returns 400 bad request' do
        params = { destination: 'tree', id: 'master', ref_type: nil, path: '../bad_path_redirect' }

        get switch_project_refs_path(project), params: params

        expect(response).to have_gitlab_http_status(:bad_request)
      end
    end

    context 'with an invalid path parameter' do
      it 'returns 400 bad request' do
        params = { destination: 'graphs_commits', id: 'master', ref_type: nil, path: '*' }

        get switch_project_refs_path(project), params: params

        expect(response).to have_gitlab_http_status(:bad_request)
      end
    end
  end

  describe 'GET /:namespace_id/:project_id/-/refs/:id/logs_tree/*path' do
    let(:path) { 'foo/bar/baz.html' }

    def logs_tree_path(id: 'master', format: nil, **params)
      logs_file_project_ref_path(project, id, path, format: format, **params)
    end

    def default_get(format = :html)
      get logs_tree_path(format: format)
    end

    def xhr_get(format = :html, params = {})
      get logs_tree_path(format: format, **params), xhr: true
    end

    context 'when user is unauthenticated' do
      let_it_be(:project) { create(:project, :repository, :public) }

      it 'renders 200' do
        xhr_get(:json)

        expect(response).to have_gitlab_http_status(:ok)
      end

      context 'when requested ref is not default branch' do
        it 'renders 401' do
          xhr_get(:json, id: 'feature')

          expect(response).to have_gitlab_http_status(:unauthorized)
        end

        context 'when "require_login_for_commit_tree" FF is disabled' do
          before do
            stub_feature_flags(require_login_for_commit_tree: false)
          end

          it 'is successful' do
            xhr_get(:json, id: 'feature')

            expect(response).to have_gitlab_http_status(:ok)
          end
        end
      end
    end

    context 'when user authenticated' do
      before do
        sign_in(user)
      end

      it 'never throws MissingTemplate' do
        expect { default_get }.not_to raise_error
        expect { xhr_get(:json) }.not_to raise_error
        expect { xhr_get }.not_to raise_error
      end

      it 'renders 404 for HTML requests' do
        xhr_get

        expect(response).to be_not_found
      end

      context 'when ref is incorrect' do
        it 'returns 404 page' do
          xhr_get(:json, id: '.')

          expect(response).to be_not_found
        end
      end

      context 'when offset has an invalid format' do
        it 'renders JSON' do
          xhr_get(:json, offset: { wrong: :format })

          expect(response).to be_successful
          expect(json_response).to be_kind_of(Array)
        end
      end

      context 'when json is requested' do
        it 'renders JSON' do
          expect(::Gitlab::GitalyClient).to receive(:allow_ref_name_caching).and_call_original

          xhr_get(:json)

          expect(response).to be_successful
          expect(json_response).to be_kind_of(Array)
        end
      end
    end
  end

  describe 'repository read rate limit', :clean_gitlab_redis_rate_limiting do
    let_it_be(:public_project) { create(:project, :public, :repository) }
    let_it_be(:owner) { public_project.owner }

    def logs_tree(target = public_project)
      get logs_tree_project_ref_path(target, target.default_branch, format: :json)
    end

    context 'when the limit is disabled (default 0)' do
      it 'does not throttle repeated requests' do
        3.times { logs_tree }

        expect(response).to have_gitlab_http_status(:ok)
      end
    end

    context 'when an anonymous per-namespace limit is configured' do
      before do
        stub_application_setting(repository_read_request_limit_unauthenticated_per_namespace: 1)
      end

      it 'throttles anonymous requests over the limit', :aggregate_failures do
        logs_tree
        expect(response).to have_gitlab_http_status(:ok)

        logs_tree
        expect(response).to have_gitlab_http_status(:too_many_requests)
      end

      it 'does not throttle authenticated requests over the anonymous limit' do
        sign_in(owner)

        3.times { logs_tree }

        expect(response).to have_gitlab_http_status(:ok)
      end
    end

    context 'when a throttled request is short-circuited' do
      before do
        stub_application_setting(repository_read_request_limit_unauthenticated_per_namespace: 1)
        logs_tree
      end

      it 'returns 429 without making Gitaly calls', :aggregate_failures do
        expect(Gitlab::GitalyClient).not_to receive(:call)

        logs_tree

        expect(response).to have_gitlab_http_status(:too_many_requests)
      end
    end

    context 'when the anonymous user cannot read the code' do
      let_it_be(:private_code_project) { create(:project, :public, :repository, :repository_private) }

      before do
        stub_application_setting(repository_read_request_limit_unauthenticated_per_namespace: 1)
      end

      it 'returns 404 instead of 429 once the limit is exhausted' do
        2.times { logs_tree(private_code_project) }

        expect(response).to have_gitlab_http_status(:not_found)
      end
    end
  end
end
