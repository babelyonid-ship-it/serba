# frozen_string_literal: true

require 'spec_helper'

RSpec.describe JiraConnect::SubscriptionsController, :with_current_organization, feature_category: :integrations do
  describe 'GET /-/jira_connect/subscriptions' do
    let_it_be(:installation) do
      create(
        :jira_connect_installation,
        instance_url: 'http://self-managed-gitlab.com',
        organization: current_organization
      )
    end

    let(:qsh) do
      Atlassian::Jwt.create_query_string_hash('https://gitlab.test/subscriptions', 'GET', 'https://gitlab.test')
    end

    let(:jwt) { Atlassian::Jwt.encode({ iss: installation.client_key, qsh: qsh }, installation.shared_secret) }
    let(:cors_request_headers) { { 'Origin' => 'https://gitlab.com' } }
    let(:path) { '/-/jira_connect/subscriptions' }
    let(:params) { { jwt: jwt } }

    before do
      stub_application_setting(jira_connect_proxy_url: 'https://gitlab.com')
    end

    subject(:content_security_policy) do
      get path, params: params, headers: cors_request_headers

      response.headers['Content-Security-Policy']
    end

    shared_examples 'returns 403' do
      it 'returns 403' do
        get path, params: params, headers: cors_request_headers

        expect(response).to have_gitlab_http_status(:forbidden)
      end
    end

    it { is_expected.to include('http://self-managed-gitlab.com/-/jira_connect/') }
    it { is_expected.to include('http://self-managed-gitlab.com/api/') }
    it { is_expected.to include('http://self-managed-gitlab.com/oauth/') }
    it { is_expected.to include('frame-ancestors \'self\' https://*.atlassian.net https://*.jira.com https://*.atlassian-us-gov-mod.net') }

    it 'sends no Referer header from the page #security' do
      get path, params: params, headers: cors_request_headers

      referrer = Nokogiri::HTML(response.body).at_css('head meta[name="referrer"]')

      expect(referrer['content']).to eq('no-referrer')
    end

    describe 'Atlassian Connect library' do
      include ContentSecurityPolicyHelpers

      let(:gov_cloud_cdn) { 'https://*.cdn.atlassian-us-gov-mod.com' }
      let(:gov_cloud_js_url) do
        'https://connect-alljs-cdn-bifrost.frontend.cdn.atlassian-us-gov-mod.com/assets/all.js'
      end

      it 'loads the commercial library', :aggregate_failures do
        get path, params: params, headers: cors_request_headers

        expect(response.body).to include('https://connect-cdn.atl-paas.net/all.js')
        expect(response.body).not_to include(gov_cloud_js_url)
        expect(find_csp_directive('script-src')).not_to include(gov_cloud_cdn)
        expect(find_csp_directive('style-src')).not_to include(gov_cloud_cdn)
      end

      context 'with an AGC installation' do
        let_it_be(:installation) do
          create(
            :jira_connect_installation,
            base_url: 'https://agc.atlassian-us-gov-mod.net',
            organization: current_organization
          )
        end

        it 'loads the AGC library and allows the AGC CDN', :aggregate_failures do
          get path, params: params, headers: cors_request_headers

          expect(response.body).to include(gov_cloud_js_url)
          expect(response.body).not_to include('https://connect-cdn.atl-paas.net/all.js')
          expect(find_csp_directive('script-src')).to include(gov_cloud_cdn)
          expect(find_csp_directive('style-src')).to include(gov_cloud_cdn)
        end
      end
    end

    context 'with additional iframe ancestors' do
      before do
        allow(Gitlab.config.jira_connect).to receive(:additional_iframe_ancestors).and_return(['http://localhost:*', 'http://dev.gitlab.com'])
      end

      it 'appends the additional ancestors to frame-ancestors' do
        is_expected.to include(
          'frame-ancestors \'self\' https://*.atlassian.net https://*.jira.com https://*.atlassian-us-gov-mod.net ' \
            'http://localhost:* http://dev.gitlab.com'
        )
      end

      context 'and display_url is different from base_url' do
        let_it_be(:installation) do
          create(:jira_connect_installation,
            organization: current_organization,
            base_url: 'https://jira.atlassian.net',
            display_url: 'https://custom.jira.com',
            instance_url: 'http://self-managed-gitlab.com')
        end

        it 'also appends the display_url to frame-ancestors' do
          is_expected.to include(
            'frame-ancestors \'self\' https://*.atlassian.net https://*.jira.com https://*.atlassian-us-gov-mod.net ' \
              'http://localhost:* http://dev.gitlab.com https://custom.jira.com'
          )
        end
      end
    end

    context 'with no self-managed instance configured' do
      let_it_be(:installation) do
        create(:jira_connect_installation, instance_url: '', organization: current_organization)
      end

      it { is_expected.not_to include('http://self-managed-gitlab.com/-/jira_connect/') }
      it { is_expected.not_to include('http://self-managed-gitlab.com/api/') }
      it { is_expected.not_to include('http://self-managed-gitlab.com/oauth/') }
    end

    context 'when json format' do
      let(:path) { '/-/jira_connect/subscriptions.json' }

      it 'allows cross-origin requests', :aggregate_failures do
        get path, params: params, headers: cors_request_headers

        expect(response.headers['Access-Control-Allow-Origin']).to eq 'https://gitlab.com'
        expect(response.headers['Access-Control-Allow-Methods']).to eq 'GET, OPTIONS'
        expect(response.headers['Access-Control-Allow-Credentials']).to be_nil
      end
    end

    context 'with invalid JWT' do
      context 'with malformed JWT' do
        let(:params) { { jwt: '123' } }

        it_behaves_like 'returns 403'
      end

      context 'with nil JWT' do
        let(:params) { { jwt: nil } }

        it_behaves_like 'returns 403'
      end

      context 'with empty JWT' do
        let(:params) { { jwt: '' } }

        it_behaves_like 'returns 403'
      end

      context 'with oversized JWT' do
        let(:params) { { jwt: 'x' * 9.kilobytes } }

        it_behaves_like 'returns 403'
      end

      context 'with JWT signed with wrong secret' do
        let(:jwt) { Atlassian::Jwt.encode({ iss: installation.client_key, qsh: qsh }, 'wrong_shared_secret') }

        it_behaves_like 'returns 403'
      end
    end

    context 'with invalid qsh' do
      let(:qsh) { Atlassian::Jwt.create_query_string_hash('https://gitlab.test/invalid', 'GET', 'https://gitlab.test') }

      it_behaves_like 'returns 403'
    end
  end

  describe 'OPTIONS /-/jira_connect/subscriptions' do
    let(:cors_request_headers) { { 'Origin' => 'https://gitlab.com', 'access-control-request-method' => 'GET' } }

    before do
      stub_application_setting(jira_connect_proxy_url: 'https://gitlab.com')
    end

    it 'allows cross-origin requests', :aggregate_failures do
      options '/-/jira_connect/subscriptions.json', headers: cors_request_headers

      expect(response.headers['Access-Control-Allow-Origin']).to eq 'https://gitlab.com'
      expect(response.headers['Access-Control-Allow-Methods']).to eq 'GET, OPTIONS'
      expect(response.headers['Access-Control-Allow-Credentials']).to be_nil
    end
  end

  describe 'OPTIONS /-/jira_connect/subscriptions/:id' do
    let(:cors_request_headers) { { 'Origin' => 'https://gitlab.com', 'access-control-request-method' => 'DELETE' } }

    before do
      stub_application_setting(jira_connect_proxy_url: 'https://gitlab.com')
    end

    it 'allows cross-origin requests', :aggregate_failures do
      options '/-/jira_connect/subscriptions/1', headers: cors_request_headers

      expect(response.headers['Access-Control-Allow-Origin']).to eq 'https://gitlab.com'
      expect(response.headers['Access-Control-Allow-Methods']).to eq 'DELETE, OPTIONS'
      expect(response.headers['Access-Control-Allow-Credentials']).to be_nil
    end
  end

  describe 'DELETE /-/jira_connect/subscriptions/:id' do
    let_it_be(:installation) do
      create(
        :jira_connect_installation,
        instance_url: 'http://self-managed-gitlab.com',
        organization: current_organization
      )
    end

    let_it_be(:subscription) { create(:jira_connect_subscription, installation: installation) }
    let(:stub_service_response) { ::ServiceResponse.success }

    let(:qsh) do
      Atlassian::Jwt.create_query_string_hash('https://gitlab.test/subscriptions', 'GET', 'https://gitlab.test')
    end

    let(:jwt) { Atlassian::Jwt.encode({ iss: installation.client_key, qsh: qsh }, installation.shared_secret) }
    let(:cors_request_headers) { { 'Origin' => 'https://gitlab.com' } }
    let(:params) { { jwt: jwt, format: :json } }

    before do
      stub_application_setting(jira_connect_proxy_url: 'https://gitlab.com')
      allow_next_instance_of(JiraConnectSubscriptions::DestroyService) do |service|
        allow(service).to receive(:execute).and_return(stub_service_response)
      end
    end

    it 'allows cross-origin requests', :aggregate_failures do
      delete "/-/jira_connect/subscriptions/#{subscription.id}", params: params, headers: cors_request_headers

      expect(response.headers['Access-Control-Allow-Origin']).to eq 'https://gitlab.com'
      expect(response.headers['Access-Control-Allow-Methods']).to eq 'DELETE, OPTIONS'
      expect(response.headers['Access-Control-Allow-Credentials']).to be_nil
      expect(response).to have_gitlab_http_status(:ok)
    end

    context 'when the service responds with an error' do
      let(:stub_service_response) { ::ServiceResponse.error(message: 'some error', reason: :unprocessable_entity) }

      it 'rejects request with status-code', :aggregate_failures do
        delete "/-/jira_connect/subscriptions/#{subscription.id}", params: params, headers: cors_request_headers

        expect(response.headers['Access-Control-Allow-Origin']).to eq 'https://gitlab.com'
        expect(response.headers['Access-Control-Allow-Methods']).to eq 'DELETE, OPTIONS'
        expect(response.headers['Access-Control-Allow-Credentials']).to be_nil
        expect(response.body).to eq "{\"error\":\"some error\"}"
        expect(response).to have_gitlab_http_status(:unprocessable_entity)
      end
    end

    context 'when JWT contains user information' do
      let(:jwt) do
        Atlassian::Jwt.encode({
          iss: installation.client_key,
          qsh: qsh,
          sub: 'atlassian_user_123'
        }, installation.shared_secret)
      end

      before do
        allow_next_instance_of(Atlassian::JiraConnect::Client) do |instance|
          allow(instance).to receive(:user_info)
              .with('atlassian_user_123')
              .and_return({ 'displayName' => 'John Doe' })
        end
      end

      it 'processes delete requests with user context' do
        delete "/-/jira_connect/subscriptions/#{subscription.id}", params: params, headers: cors_request_headers

        expect(response).to have_gitlab_http_status(:ok)
      end
    end

    context 'when JWT has no sub claim' do
      let(:jwt) do
        Atlassian::Jwt.encode({
          iss: installation.client_key,
          qsh: qsh
        }, installation.shared_secret)
      end

      it 'processes delete request without jira_user' do
        delete "/-/jira_connect/subscriptions/#{subscription.id}", params: params, headers: cors_request_headers

        expect(response).to have_gitlab_http_status(:ok)
      end
    end
  end

  describe 'GET /-/jira_connect/subscriptions with a Forge Invocation Token' do
    include_context 'with a Forge Invocation Token'

    let_it_be_with_reload(:installation) { create(:jira_connect_installation, organization: current_organization) }
    let_it_be(:subscription) { create(:jira_connect_subscription, installation: installation) }

    before do
      installation.update!(forge_installation_xid: forge_installation_xid, cloud_id: forge_cloud_id)
    end

    it 'returns the subscriptions as JSON', :aggregate_failures do
      get '/-/jira_connect/subscriptions.json', headers: forge_headers

      expect(response).to have_gitlab_http_status(:ok)
      expect(json_response['subscriptions'].size).to eq(1)
    end

    it 'returns 403 for the HTML page' do
      get '/-/jira_connect/subscriptions', headers: forge_headers

      expect(response).to have_gitlab_http_status(:forbidden)
    end

    context 'when the feature flag is disabled' do
      before do
        stub_feature_flags(jira_connect_accept_forge_invocation_tokens: false)
      end

      it 'returns 403' do
        get '/-/jira_connect/subscriptions.json', headers: forge_headers

        expect(response).to have_gitlab_http_status(:forbidden)
      end
    end
  end

  describe 'GET /-/jira_connect/subscriptions with a GitLab-minted token' do
    let_it_be(:installation) { create(:jira_connect_installation, organization: current_organization) }

    let(:page_url) { jira_connect_subscriptions_url }
    let(:page_jwt) do
      Integrations::JiraConnect::SessionToken.new(installation, 'jira-account-1')
        .for_url(page_url, jira_connect_base_url)
    end

    let(:jira_jwt) do
      qsh = Atlassian::Jwt.create_query_string_hash(page_url, 'GET', jira_connect_base_url)
      Atlassian::Jwt.encode({ iss: installation.client_key, sub: 'jira-account-1', qsh: qsh },
        installation.shared_secret)
    end

    def rendered_context_jwt
      Nokogiri::HTML(response.body).at_css('.js-jira-connect-app')['data-context-jwt']
    end

    def exp_claim(token)
      Atlassian::Jwt.decode(token, nil, false).first['exp']
    end

    it 'renders a context token for the API calls of the page', :aggregate_failures do
      get page_url, params: { jwt: page_jwt }

      token = Atlassian::JiraConnect::Jwt::Symmetric.new(rendered_context_jwt)

      expect(response).to have_gitlab_http_status(:ok)
      expect(token.valid?(installation.shared_secret)).to be(true)
      expect(token.verify_context_qsh_claim).to be(true)
      expect(token.sub_claim).to eq('jira-account-1')
    end

    it 'ends the context token when the page token ends' do
      token = page_jwt

      travel_to(10.minutes.from_now) do
        get page_url, params: { jwt: token }
      end

      expect(exp_claim(rendered_context_jwt)).to eq(exp_claim(token))
    end

    it 'renders no context token for a token signed by Jira', :aggregate_failures do
      get page_url, params: { jwt: jira_jwt }

      expect(response).to have_gitlab_http_status(:ok)
      expect(rendered_context_jwt).to be_nil
    end

    context 'when the feature flag is disabled' do
      before do
        stub_feature_flags(jira_connect_accept_forge_invocation_tokens: false)
      end

      it 'refuses the token' do
        get page_url, params: { jwt: page_jwt }

        expect(response).to have_gitlab_http_status(:forbidden)
      end

      it 'renders no context token for a token signed by Jira', :aggregate_failures do
        get page_url, params: { jwt: jira_jwt }

        expect(response).to have_gitlab_http_status(:ok)
        expect(rendered_context_jwt).to be_nil
      end
    end
  end

  describe 'DELETE /-/jira_connect/subscriptions/:id with a GitLab-minted context token' do
    let_it_be(:installation) do
      create(:jira_connect_installation, organization: current_organization,
        jira_api_base_url: 'https://api.atlassian.com/ex/jira/cloud-1', forge_system_token: 'system-token')
    end

    let_it_be(:subscription) { create(:jira_connect_subscription, installation: installation) }

    it 'checks that the Jira user is an admin with the Forge system token', :aggregate_failures do
      user_request = stub_request(:get, 'https://api.atlassian.com/ex/jira/cloud-1/rest/api/3/user')
        .with(query: { accountId: 'jira-account-1', expand: 'groups' },
          headers: { 'Authorization' => 'Bearer system-token' })
        .to_return(status: 200, body: { groups: { items: [{ name: 'site-admins' }] } }.to_json,
          headers: { 'Content-Type' => 'application/json' })
      jwt = Integrations::JiraConnect::SessionToken.new(installation, 'jira-account-1').for_context

      delete "/-/jira_connect/subscriptions/#{subscription.id}", params: { jwt: jwt, format: :json }

      expect(response).to have_gitlab_http_status(:ok)
      expect(user_request).to have_been_requested
    end

    it 'refuses the page token, which only opens the page', :aggregate_failures do
      jwt = Integrations::JiraConnect::SessionToken.new(installation, 'jira-account-1')
        .for_url(jira_connect_subscriptions_url, jira_connect_base_url)

      delete "/-/jira_connect/subscriptions/#{subscription.id}", params: { jwt: jwt, format: :json }

      expect(response).to have_gitlab_http_status(:forbidden)
      expect(JiraConnectSubscription.exists?(subscription.id)).to be(true)
    end

    context 'when the feature flag is disabled' do
      before do
        stub_feature_flags(jira_connect_accept_forge_invocation_tokens: false)
      end

      it 'refuses the context token', :aggregate_failures do
        jwt = Integrations::JiraConnect::SessionToken.new(installation, 'jira-account-1').for_context

        delete "/-/jira_connect/subscriptions/#{subscription.id}", params: { jwt: jwt, format: :json }

        expect(response).to have_gitlab_http_status(:forbidden)
        expect(JiraConnectSubscription.exists?(subscription.id)).to be(true)
      end
    end
  end
end
