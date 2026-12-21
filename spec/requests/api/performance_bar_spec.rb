# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Performance Bar for API requests', :request_store, :clean_gitlab_redis_cache,
  feature_category: :scalability do
  context 'with user that has access to the performance bar' do
    let_it_be(:admin) { create(:admin) }

    context 'when cookie is set to true' do
      before do
        cookies[:perf_bar_enabled] = 'true'
      end

      it 'stores performance data once for a successful response', :aggregate_failures do
        allow(Peek.adapter).to receive(:save).and_call_original

        get api("/users/#{admin.id}", admin)

        expect(response).to have_gitlab_http_status(:ok)
        expect(Peek.adapter).to have_received(:save).once
        expect(Peek.adapter.get(headers['X-Request-Id'])).not_to be_empty
      end

      it 'includes queries from the response formatter in the stored profile', :aggregate_failures do
        project = create(:project)

        get api("/projects/#{project.id}?statistics=true", admin, admin_mode: true)

        expect(response).to have_gitlab_http_status(:ok)

        profile = Gitlab::Json::SafeParser.parse(Peek.adapter.get(headers['X-Request-Id']))
        sql_queries = profile.dig('data', 'active-record', 'details').pluck('sql')

        expect(sql_queries.join).to include('project_statistics')
      end

      it 'stores performance data for a 404 response', :aggregate_failures do
        get api("/users/#{non_existing_record_id}", admin)

        expect(response).to have_gitlab_http_status(:not_found)
        expect(Peek.adapter.get(headers['X-Request-Id'])).not_to be_empty
      end

      it 'preserves the 404 response when Redis cannot save the profile', :aggregate_failures do
        error = Redis::CannotConnectError.new
        allow(Peek.adapter).to receive(:save).and_raise(error)
        allow(Gitlab::ErrorTracking).to receive(:track_exception)

        get api("/users/#{non_existing_record_id}", admin)

        expect(response).to have_gitlab_http_status(:not_found)
        expect(json_response['message']).to eq('404 User Not Found')
        expect(Gitlab::ErrorTracking).to have_received(:track_exception).with(error)
      end

      it 'stores performance data for a 500 response', :aggregate_failures do
        allow(User).to receive(:find_by).and_call_original
        allow(User).to receive(:find_by).with(id: admin.id).and_raise(ActiveRecord::QueryCanceled)

        get api("/users/#{admin.id}", admin)

        expect(response).to have_gitlab_http_status(:internal_server_error)
        expect(Peek.adapter.get(headers['X-Request-Id'])).not_to be_empty
      end
    end

    context 'when cookie is missing' do
      it 'does not store performance data' do
        get api("/users/#{admin.id}", admin)

        expect(Peek.adapter.get(headers['X-Request-Id'])).to be_nil
      end
    end
  end

  context 'with user that does not have access to the performance bar' do
    let(:user) { create(:user) }

    it 'does not store performance data' do
      cookies[:perf_bar_enabled] = 'true'

      get api("/users/#{user.id}", user)

      expect(Peek.adapter.get(headers['X-Request-Id'])).to be_nil
    end
  end

  context 'with a personal access token GitLab cannot find' do
    before do
      cookies[:perf_bar_enabled] = 'true'
    end

    context 'when the api_invalid_token_for_unknown_token feature flag is enabled' do
      before do
        stub_feature_flags(api_invalid_token_for_unknown_token: true)
      end

      it 'answers with invalid_token and does not store performance data', :aggregate_failures do
        get api('/user'), headers: { 'Private-Token' => 'glpat-notarealtokenatall0000' }

        expect(response).to have_gitlab_http_status(:unauthorized)
        expect(json_response).to eq('error' => 'invalid_token', 'error_description' => 'Bad Access Token.')
        expect(response.headers['WWW-Authenticate'])
          .to include('error="invalid_token"', 'error_description="Bad Access Token."')
        expect(Peek.adapter.get(headers['X-Request-Id'])).to be_nil
      end
    end

    context 'when the api_invalid_token_for_unknown_token feature flag is disabled' do
      before do
        stub_feature_flags(api_invalid_token_for_unknown_token: false)
      end

      it 'answers with the 401 of a request without a token and does not store performance data',
        :aggregate_failures do
        get api('/user'), headers: { 'Private-Token' => 'glpat-notarealtokenatall0000' }

        expect(response).to have_gitlab_http_status(:unauthorized)
        expect(json_response).to eq('message' => '401 Unauthorized')
        expect(response.headers).not_to have_key('WWW-Authenticate')
        expect(Peek.adapter.get(headers['X-Request-Id'])).to be_nil
      end
    end
  end
end
