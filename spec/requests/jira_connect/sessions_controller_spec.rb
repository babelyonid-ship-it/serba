# frozen_string_literal: true

require 'spec_helper'

RSpec.describe JiraConnect::SessionsController, :with_current_organization, feature_category: :integrations do
  include_context 'with a Forge Invocation Token'

  let_it_be_with_reload(:installation) { create(:jira_connect_installation, organization: current_organization) }

  before do
    installation.update!(forge_installation_xid: forge_installation_xid, cloud_id: forge_cloud_id)
  end

  describe 'POST /-/jira_connect/session' do
    subject(:post_session) { post '/-/jira_connect/session', headers: forge_headers }

    it 'returns a link to the configuration page with a token bound to it', :aggregate_failures do
      post_session

      expect(response).to have_gitlab_http_status(:ok)
      expect(json_response['expires_in']).to eq(15.minutes.to_i)

      url = json_response['subscriptions_url']
      token = Atlassian::JiraConnect::Jwt::Symmetric.new(Rack::Utils.parse_query(URI(url).query)['jwt'])

      expect(url).to start_with(jira_connect_subscriptions_url)
      expect(token.valid?(installation.shared_secret)).to be(true)
      expect(token.verify_qsh_claim(url, 'GET', jira_connect_base_url)).to be(true)
      expect(token.sub_claim).to eq(forge_principal)
    end

    it 'returns 403 with a Connect JWT' do
      jwt = Atlassian::Jwt.encode({ iss: installation.client_key, qsh: 'context-qsh' }, installation.shared_secret)

      post '/-/jira_connect/session', params: { jwt: jwt }

      expect(response).to have_gitlab_http_status(:forbidden)
    end

    context 'when the token has no Jira user' do
      let(:forge_principal) { nil }

      it 'returns 403' do
        post_session

        expect(response).to have_gitlab_http_status(:forbidden)
      end
    end

    context 'when the token belongs to an unknown installation' do
      before do
        installation.update!(forge_installation_xid: nil, cloud_id: 'other-cloud')
      end

      it 'returns 403' do
        post_session

        expect(response).to have_gitlab_http_status(:forbidden)
      end
    end

    context 'when the installation has no Connect credentials' do
      let_it_be_with_reload(:installation) do
        create(:jira_connect_installation, :forge, organization: current_organization)
      end

      it 'returns 422' do
        post_session

        expect(response).to have_gitlab_http_status(:unprocessable_entity)
      end
    end

    context 'when the installation points to a self-managed instance' do
      before do
        installation.update!(instance_url: 'https://gitlab.example.com')
      end

      it 'returns 422' do
        post_session

        expect(response).to have_gitlab_http_status(:unprocessable_entity)
      end
    end

    context 'when the feature flag is disabled' do
      before do
        stub_feature_flags(jira_connect_accept_forge_invocation_tokens: false)
      end

      it 'returns 403' do
        post_session

        expect(response).to have_gitlab_http_status(:forbidden)
      end
    end
  end
end
