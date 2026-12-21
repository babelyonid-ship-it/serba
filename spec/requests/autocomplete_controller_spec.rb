# frozen_string_literal: true

require 'spec_helper'

RSpec.describe AutocompleteController, feature_category: :code_review_workflow do
  describe 'merge request branches rate limit', :clean_gitlab_redis_rate_limiting do
    let_it_be(:group) { create(:group, :public) }
    let_it_be(:project) { create(:project, :public, group: group) }
    let_it_be(:other_project) { create(:project, :public) }
    let_it_be(:private_project) { create(:project, :private) }
    let_it_be(:private_group) { create(:group, :private) }
    let_it_be(:user) { create(:user) }
    let_it_be(:other_user) { create(:user) }

    let(:ip) { '10.0.0.1' }
    let(:other_ip) { '10.0.0.2' }

    before do
      stub_application_setting(
        merge_request_branches_autocomplete_request_limit: 1,
        merge_request_branches_autocomplete_unauthenticated_request_limit: 1
      )
    end

    def branches(target, action: :target, from: ip)
      params = target.is_a?(Group) ? { group_id: target.id } : { project_id: target.id }
      path = public_send(:"autocomplete_merge_request_#{action}_branches_path")

      get path, params: params, env: { REMOTE_ADDR: from }
    end

    context 'when signed in' do
      before do
        sign_in(user)
      end

      it_behaves_like 'rate limited endpoint', rate_limit_key: :merge_request_branches_autocomplete do
        let(:current_user) { user }

        def request
          branches(project)
        end

        def request_with_second_scope
          sign_in(other_user)
          branches(project)
        end
      end

      it 'counts requests from one user across projects, groups, actions and IP addresses' do
        stub_application_setting(merge_request_branches_autocomplete_request_limit: 3)

        branches(project)
        branches(group, action: :source)
        branches(other_project, from: other_ip)

        expect(response).to have_gitlab_http_status(:ok)

        branches(project, action: :source)

        expect(response).to have_gitlab_http_status(:too_many_requests)
      end

      it 'counts against the user' do
        expect(Gitlab::ApplicationRateLimiter).to receive(:throttled_request?)
          .with(anything, user, :merge_request_branches_autocomplete, scope: { user: user })
          .and_call_original

        branches(project)
      end

      it 'does not count against the anonymous limit of the IP address' do
        2.times { branches(project) }

        expect(
          Gitlab::ApplicationRateLimiter.peek(:merge_request_branches_autocomplete_unauthenticated, scope: { ip: ip })
        ).to be(false)
      end
    end

    context 'when anonymous' do
      it_behaves_like 'rate limited endpoint', rate_limit_key: :merge_request_branches_autocomplete_unauthenticated do
        let(:current_user) { nil }

        def request
          branches(project)
        end

        def request_with_second_scope
          branches(project, from: other_ip)
        end
      end

      it 'counts requests from one IP address across projects, groups and actions' do
        stub_application_setting(merge_request_branches_autocomplete_unauthenticated_request_limit: 3)

        branches(project)
        branches(group, action: :source)
        branches(other_project)

        expect(response).to have_gitlab_http_status(:ok)

        branches(project, action: :source)

        expect(response).to have_gitlab_http_status(:too_many_requests)
      end

      it 'keeps a separate counter for each IP address', :aggregate_failures do
        branches(project)

        expect(response).to have_gitlab_http_status(:ok)

        branches(project)

        expect(response).to have_gitlab_http_status(:too_many_requests)

        branches(project, from: other_ip)

        expect(response).to have_gitlab_http_status(:ok)
      end

      it 'counts against the IP address' do
        expect(Gitlab::ApplicationRateLimiter).to receive(:throttled_request?)
          .with(anything, nil, :merge_request_branches_autocomplete_unauthenticated, scope: { ip: ip })
          .and_call_original

        branches(group)
      end

      it 'does not count against the signed-in limit of a user' do
        2.times { branches(project) }

        sign_in(user)
        branches(project)

        expect(response).to have_gitlab_http_status(:ok)
      end
    end

    context 'when the target is not readable' do
      it 'returns an empty list for a project' do
        branches(private_project)

        expect(response).to have_gitlab_http_status(:ok)
        expect(json_response).to be_empty
      end

      it 'returns an empty list for a group without running the finder' do
        create(:merge_request, source_project: project, target_project: project)

        expect_next_instance_of(MergeRequestsFinder) do |finder|
          expect(finder).not_to receive(:execute)
        end

        branches(private_group)

        expect(response).to have_gitlab_http_status(:ok)
        expect(json_response).to be_empty
      end

      it 'counts requests for a project or group the caller cannot read' do
        branches(private_project)
        branches(private_group)

        expect(response).to have_gitlab_http_status(:too_many_requests)
      end

      it 'counts requests for a project or group that does not exist', :aggregate_failures do
        get autocomplete_merge_request_target_branches_path, params: { project_id: non_existing_record_id }
        expect(response).to have_gitlab_http_status(:not_found)

        get autocomplete_merge_request_target_branches_path, params: { group_id: non_existing_record_id }
        expect(response).to have_gitlab_http_status(:too_many_requests)
      end
    end

    it 'counts requests without a project or group', :aggregate_failures do
      get autocomplete_merge_request_target_branches_path
      expect(response).to have_gitlab_http_status(:bad_request)

      get autocomplete_merge_request_target_branches_path
      expect(response).to have_gitlab_http_status(:too_many_requests)
    end

    context 'when the limits are set to 0' do
      before do
        stub_application_setting(
          merge_request_branches_autocomplete_request_limit: 0,
          merge_request_branches_autocomplete_unauthenticated_request_limit: 0
        )
      end

      it 'does not throttle anonymous callers' do
        3.times { branches(project) }

        expect(response).to have_gitlab_http_status(:ok)
      end

      it 'does not throttle signed-in users' do
        sign_in(user)
        3.times { branches(project) }

        expect(response).to have_gitlab_http_status(:ok)
      end
    end

    context 'when merge_request_branches_autocomplete_rate_limit is enabled only for one user' do
      before do
        stub_feature_flags(merge_request_branches_autocomplete_rate_limit: user)
      end

      it 'throttles that user' do
        sign_in(user)
        2.times { branches(project) }

        expect(response).to have_gitlab_http_status(:too_many_requests)
      end

      it 'does not throttle anonymous callers' do
        2.times { branches(project) }

        expect(response).to have_gitlab_http_status(:ok)
      end
    end

    context 'when merge_request_branches_autocomplete_rate_limit is enabled only for the instance' do
      before do
        stub_feature_flags(merge_request_branches_autocomplete_rate_limit: Feature.gitlab_instance)
      end

      it 'throttles anonymous callers' do
        2.times { branches(project) }

        expect(response).to have_gitlab_http_status(:too_many_requests)
      end
    end

    context 'when merge_request_branches_autocomplete_rate_limit is disabled' do
      before do
        stub_feature_flags(merge_request_branches_autocomplete_rate_limit: false)
      end

      it 'logs anonymous requests over the limit without blocking them' do
        log_state =
          'applimiter_merge_request_branches_autocomplete_unauthenticated:limit_mr_branch_autocomplete_unauth_by_ip_log'
        states = track_rate_limit_states('applimiter_merge_request_branches_autocomplete_unauthenticated')

        2.times do
          branches(project)

          expect(response).to have_gitlab_http_status(:ok)
        end

        expect(states).to eq(["#{log_state}:allow", "#{log_state}:log"])
      end

      it 'logs signed-in requests over the limit without blocking them' do
        log_state = 'applimiter_merge_request_branches_autocomplete:limit_mr_branch_autocomplete_by_user_log'
        states = track_rate_limit_states('applimiter_merge_request_branches_autocomplete')
        sign_in(user)

        2.times do
          branches(project)

          expect(response).to have_gitlab_http_status(:ok)
        end

        expect(states).to eq(["#{log_state}:allow", "#{log_state}:log"])
      end
    end

    # @note RequestStore::Middleware clears the store when the request ends, so read the state while it runs.
    def track_rate_limit_states(limiter_name)
      states = []
      allow(Gitlab::Instrumentation::RateLimitState).to receive(:track).and_wrap_original do |original, results|
        original.call(results)
        next unless results.key?(limiter_name)

        states << Gitlab::Instrumentation::RateLimitState.payload[:rate_limit_state].last
      end

      states
    end
  end
end
