# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Projects::BlameController, feature_category: :source_code_management do
  describe 'repository read rate limit', :clean_gitlab_redis_rate_limiting do
    let_it_be(:public_project) { create(:project, :public, :repository) }
    let_it_be(:owner) { public_project.owner }
    let(:id) { "#{public_project.default_branch}/files/ruby/popen.rb" }

    def show_blame(target = public_project)
      get project_blame_path(target, id)
    end

    context 'when the limit is disabled (default 0)' do
      it 'does not throttle repeated requests' do
        3.times { show_blame }

        expect(response).to have_gitlab_http_status(:ok)
      end
    end

    context 'when an anonymous per-namespace limit is configured' do
      before do
        stub_application_setting(repository_read_request_limit_unauthenticated_per_namespace: 1)
      end

      it 'throttles anonymous requests over the limit', :aggregate_failures do
        show_blame
        expect(response).to have_gitlab_http_status(:ok)

        show_blame
        expect(response).to have_gitlab_http_status(:too_many_requests)
      end

      it 'does not throttle authenticated requests over the anonymous limit' do
        sign_in(owner)

        3.times { show_blame }

        expect(response).to have_gitlab_http_status(:ok)
      end
    end

    context 'when a throttled request is short-circuited' do
      before do
        stub_application_setting(repository_read_request_limit_unauthenticated_per_namespace: 1)
        show_blame
      end

      it 'returns 429 without making Gitaly calls', :aggregate_failures do
        expect(Gitlab::GitalyClient).not_to receive(:call)

        show_blame

        expect(response).to have_gitlab_http_status(:too_many_requests)
      end
    end

    context 'when the anonymous user cannot read the code' do
      let_it_be(:private_code_project) { create(:project, :public, :repository, :repository_private) }

      before do
        stub_application_setting(repository_read_request_limit_unauthenticated_per_namespace: 1)
      end

      it 'returns 404 instead of 429 once the limit is exhausted' do
        2.times { show_blame(private_code_project) }

        expect(response).to have_gitlab_http_status(:not_found)
      end
    end
  end
end
