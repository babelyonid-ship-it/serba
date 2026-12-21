# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'OAuth Authorization Code Flow with a Client ID Metadata Document client_id',
  feature_category: :system_access do
  include StubRequests

  let_it_be_with_reload(:organization) { create(:organization) }
  let_it_be(:user) { create(:user, :with_namespace, organizations: [organization]) }
  let_it_be(:cimd_url) { 'https://client.example.com/oauth/client.json' }
  let_it_be(:application) do
    create(:oauth_application, organization: organization, cimd_url: cimd_url, confidential: false,
      redirect_uri: 'http://localhost:8080/callback', scopes: 'mcp')
  end

  let(:client_id) { cimd_url }
  let(:code_verifier) { SecureRandom.urlsafe_base64(64) }
  let(:code_challenge) { Base64.urlsafe_encode64(Digest::SHA256.digest(code_verifier), padding: false) }

  let(:authorization_params) do
    {
      client_id: client_id,
      response_type: 'code',
      redirect_uri: application.redirect_uri,
      scope: 'mcp',
      code_challenge: code_challenge,
      code_challenge_method: 'S256',
      state: 'abcd'
    }
  end

  before do
    sign_in(user)
  end

  def authorization_code
    post '/oauth/authorize', params: authorization_params
    Addressable::URI.parse(response.location).query_values['code']
  end

  def authorization_code_with_uid
    post '/oauth/authorize', params: authorization_params.merge(client_id: application.uid)
    Addressable::URI.parse(response.location).query_values['code']
  end

  def exchange(code, **overrides)
    post '/oauth/token', params: {
      client_id: cimd_url,
      grant_type: 'authorization_code',
      redirect_uri: application.redirect_uri,
      code: code,
      code_verifier: code_verifier
    }.merge(overrides)
  end

  it 'renders the consent screen for the application registered for the URL' do
    get '/oauth/authorize', params: authorization_params

    expect(response).to have_gitlab_http_status(:ok)
    expect(response.body).to include(application.name)
  end

  it 'issues an access token for the application', :aggregate_failures do
    exchange(authorization_code)

    expect(response).to have_gitlab_http_status(:ok)
    expect(OauthAccessToken.by_token(json_response['access_token']).application).to eq(application)
  end

  it 'refreshes the access token using the URL as client_id' do
    exchange(authorization_code)

    post '/oauth/token', params: {
      client_id: cimd_url, grant_type: 'refresh_token', refresh_token: json_response['refresh_token']
    }

    expect(response).to have_gitlab_http_status(:ok)
  end

  it 'revokes the access token using the URL as client_id', :aggregate_failures do
    exchange(authorization_code)
    access_token = json_response['access_token']

    post '/oauth/revoke', params: { client_id: cimd_url, token: access_token }

    expect(response).to have_gitlab_http_status(:ok)
    expect(OauthAccessToken.by_token(access_token)).to be_revoked
  end

  it 'does not revoke the access token using another application URL as client_id', :aggregate_failures do
    create(:oauth_application, organization: organization, cimd_url: 'https://other.example.com/client.json',
      confidential: false, redirect_uri: application.redirect_uri, scopes: 'mcp')
    exchange(authorization_code)
    access_token = json_response['access_token']

    post '/oauth/revoke', params: { client_id: 'https://other.example.com/client.json', token: access_token }

    expect(response).to have_gitlab_http_status(:forbidden)
    expect(OauthAccessToken.by_token(access_token)).not_to be_revoked
  end

  it 'does not revoke the access token using another application URL and a refresh_token hint',
    :aggregate_failures do
    create(:oauth_application, organization: organization, cimd_url: 'https://other.example.com/client.json',
      confidential: false, redirect_uri: application.redirect_uri, scopes: 'mcp')
    exchange(authorization_code)
    access_token = json_response['access_token']

    post '/oauth/revoke', params: {
      client_id: 'https://other.example.com/client.json', token: access_token, token_type_hint: 'refresh_token'
    }

    expect(response).to have_gitlab_http_status(:forbidden)
    expect(OauthAccessToken.by_token(access_token)).not_to be_revoked
  end

  it 'limits the token to the mcp scope when another scope is requested' do
    post '/oauth/authorize', params: authorization_params.merge(scope: 'api')
    exchange(Addressable::URI.parse(response.location).query_values['code'])

    expect(json_response['scope']).to eq('mcp')
  end

  it 'requires PKCE on authorization' do
    get '/oauth/authorize', params: authorization_params.except(:code_challenge, :code_challenge_method)

    expect(response.body)
      .to include('PKCE code_challenge is required for OAuth applications that use a Client ID Metadata Document.')
  end

  it 'requires PKCE on token exchange', :aggregate_failures do
    exchange(authorization_code, code_verifier: nil)

    expect(response).to have_gitlab_http_status(:bad_request)
    expect(json_response['error_description'])
      .to eq('PKCE code_verifier is required for OAuth applications that use a Client ID Metadata Document')
  end

  it 'rejects a code exchanged with another application URL as client_id', :aggregate_failures do
    create(:oauth_application, organization: organization, cimd_url: 'https://other.example.com/client.json',
      confidential: false, redirect_uri: application.redirect_uri, scopes: 'mcp')

    exchange(authorization_code, client_id: 'https://other.example.com/client.json')

    expect(response).to have_gitlab_http_status(:unauthorized)
    expect(json_response['error']).to eq('invalid_client')
  end

  it 'rejects an unknown code exchanged with the URL as client_id', :aggregate_failures do
    exchange('unknown-code')

    expect(response).to have_gitlab_http_status(:unauthorized)
    expect(json_response['error']).to eq('invalid_client')
  end

  it 'revokes an access token sent with a refresh_token hint', :aggregate_failures do
    exchange(authorization_code)
    access_token = json_response['access_token']

    post '/oauth/revoke', params: { client_id: cimd_url, token: access_token, token_type_hint: 'refresh_token' }

    expect(response).to have_gitlab_http_status(:ok)
    expect(OauthAccessToken.by_token(access_token)).to be_revoked
  end

  it 'answers 200 when revoking an unknown token with the URL as client_id' do
    post '/oauth/revoke', params: { client_id: cimd_url, token: 'unknown-token' }

    expect(response).to have_gitlab_http_status(:ok)
  end

  context 'when the document registers localhost without a port' do
    let_it_be(:localhost_cimd_url) { 'https://localhost-client.example.com/client.json' }
    let_it_be(:localhost_application) do
      create(:oauth_application, organization: organization, cimd_url: localhost_cimd_url, confidential: false,
        redirect_uri: %w[
          http://localhost/callback http://127.0.0.1/callback https://localhost-client.example.com/callback
        ].join("\n"), scopes: 'mcp')
    end

    let(:client_id) { localhost_cimd_url }
    let(:authorization_params) { super().merge(redirect_uri: redirect_uri) }

    context 'when the client calls back on localhost with a port' do
      let(:redirect_uri) { 'http://localhost:56663/callback' }

      it 'issues an access token for the application', :aggregate_failures do
        post '/oauth/authorize', params: authorization_params
        exchange(Addressable::URI.parse(response.location).query_values['code'],
          client_id: client_id, redirect_uri: redirect_uri)

        expect(response).to have_gitlab_http_status(:ok)
        expect(OauthAccessToken.by_token(json_response['access_token']).application).to eq(localhost_application)
      end

      it 'refuses to exchange the code on a different port', :aggregate_failures do
        post '/oauth/authorize', params: authorization_params
        exchange(Addressable::URI.parse(response.location).query_values['code'],
          client_id: client_id, redirect_uri: 'http://localhost:56664/callback')

        expect(response).to have_gitlab_http_status(:bad_request)
        expect(json_response['error']).to eq('invalid_grant')
      end

      context 'when the oauth_client_id_metadata_documents feature flag is disabled' do
        let(:client_id) { localhost_application.uid }

        before do
          stub_feature_flags(oauth_client_id_metadata_documents: false)
        end

        it 'refuses the callback' do
          get '/oauth/authorize', params: authorization_params

          expect(response.body).to include('The redirect URI included is not valid.')
        end
      end
    end

    where(:redirect_uri) do
      %w[
        http://localhost:56663/other
        http://user@localhost:56663/callback
        https://localhost:56663/callback
        http://localhost.example.com:56663/callback
        http://example.com:56663/callback
        http://LOCALHOST:56663/callback
        http://localhost.:56663/callback
        http://localhost:56663/callback#frag
        http://localhost:56663/callback?foo=bar
        http://[::1]:56663/callback
      ]
    end

    with_them do
      it 'refuses the callback' do
        get '/oauth/authorize', params: authorization_params

        expect(response.body).to include('The redirect URI included is not valid.')
      end
    end
  end

  context 'when the document registers only a loopback IP address' do
    let_it_be(:ip_cimd_url) { 'https://ip-client.example.com/client.json' }
    let_it_be(:ip_application) do
      create(:oauth_application, organization: organization, cimd_url: ip_cimd_url, confidential: false,
        redirect_uri: 'http://127.0.0.1/callback', scopes: 'mcp')
    end

    let(:client_id) { ip_cimd_url }
    let(:authorization_params) { super().merge(redirect_uri: 'http://localhost:56663/callback') }

    it 'refuses a localhost callback' do
      get '/oauth/authorize', params: authorization_params

      expect(response.body).to include('The redirect URI included is not valid.')
    end
  end

  context 'when the document registers localhost with a port' do
    let_it_be(:ported_cimd_url) { 'https://ported-client.example.com/client.json' }
    let_it_be(:ported_application) do
      create(:oauth_application, organization: organization, cimd_url: ported_cimd_url, confidential: false,
        redirect_uri: 'http://localhost:8080/callback', scopes: 'mcp')
    end

    let(:client_id) { ported_cimd_url }
    let(:authorization_params) { super().merge(redirect_uri: 'http://localhost:56663/callback') }

    it 'accepts a callback on another port' do
      post '/oauth/authorize', params: authorization_params

      expect(Addressable::URI.parse(response.location).query_values).to include('code')
    end
  end

  context 'when an application without a document registers localhost without a port' do
    let_it_be(:localhost_application) do
      create(:oauth_application, organization: organization, confidential: false,
        redirect_uri: 'http://localhost/callback', scopes: 'mcp')
    end

    let(:authorization_params) do
      super().merge(client_id: localhost_application.uid, redirect_uri: 'http://localhost:56663/callback')
    end

    it 'refuses a localhost callback with a port' do
      get '/oauth/authorize', params: authorization_params

      expect(response.body).to include('The redirect URI included is not valid.')
    end
  end

  context 'when no application is registered for the URL in this organization' do
    let(:client_id) { 'https://new.example.com/oauth/client.json' }
    let(:redirect_uri) { 'http://127.0.0.1:33418/callback' }
    let(:authorization_params) { super().merge(redirect_uri: redirect_uri) }
    let(:document) do
      {
        client_id: client_id,
        client_name: 'New MCP client',
        redirect_uris: [redirect_uri],
        token_endpoint_auth_method: 'none'
      }
    end

    let(:document_status) { 200 }
    let!(:document_request) do
      stub_full_request(client_id, port: 443).to_return(status: document_status, body: document.to_json,
        headers: { 'Content-Type' => 'application/json' })
    end

    let(:created_application) { Authn::OauthApplication.find_by_cimd_url(organization, client_id) }

    it 'creates the application from the document and renders the consent screen', :aggregate_failures do
      get '/oauth/authorize', params: authorization_params

      expect(response).to have_gitlab_http_status(:ok)
      expect(response.body).to include('New MCP client (new.example.com)')
      expect(created_application).to have_attributes(owner: nil, dynamic: false, redirect_uri: redirect_uri)
    end

    it 'issues an access token for the created application', :aggregate_failures do
      post '/oauth/authorize', params: authorization_params
      exchange(Addressable::URI.parse(response.location).query_values['code'],
        client_id: client_id, redirect_uri: redirect_uri)

      expect(response).to have_gitlab_http_status(:ok)
      expect(OauthAccessToken.by_token(json_response['access_token']).application).to eq(created_application)
    end

    it 'does not fetch the document again on later requests' do
      2.times { get '/oauth/authorize', params: authorization_params }

      expect(document_request).to have_been_requested.once
    end

    it 'limits the token to the mcp scope' do
      post '/oauth/authorize', params: authorization_params.merge(scope: 'api mcp_orbit')
      exchange(Addressable::URI.parse(response.location).query_values['code'],
        client_id: client_id, redirect_uri: redirect_uri)

      expect(json_response['scope']).to eq('mcp')
    end

    context 'when the URL is registered in another organization' do
      before_all do
        create(:oauth_application, cimd_url: 'https://new.example.com/oauth/client.json', confidential: false,
          redirect_uri: 'http://127.0.0.1:33418/callback', scopes: 'mcp')
      end

      it 'creates a separate application for this organization' do
        get '/oauth/authorize', params: authorization_params

        expect(created_application.organization).to eq(organization)
      end
    end

    context 'when the document cannot be fetched' do
      let(:document_status) { 404 }

      it 'shows why and does not create an application', :aggregate_failures do
        get '/oauth/authorize', params: authorization_params

        expect(response).to have_gitlab_http_status(:bad_request)
        expect(response.body)
          .to include('Client registration failed: Client ID Metadata Document could not be fetched')
        expect(created_application).to be_nil
      end
    end

    context 'when the user has created too many applications' do
      before do
        allow(Gitlab::ApplicationRateLimiter).to receive(:throttled?).and_call_original
        allow(Gitlab::ApplicationRateLimiter).to receive(:throttled?)
          .with(:oauth_client_id_metadata_document_registration, scope: { user: user }).and_return(true)
      end

      it 'returns 429 without fetching the document', :aggregate_failures do
        get '/oauth/authorize', params: authorization_params

        expect(response).to have_gitlab_http_status(:too_many_requests)
        expect(response.headers['Retry-After']).to eq(1.hour.to_i.to_s)
        expect(document_request).not_to have_been_requested
      end
    end

    context 'when the IP address has created too many applications' do
      before do
        allow(Gitlab::ApplicationRateLimiter).to receive(:throttled?).and_call_original
        allow(Gitlab::ApplicationRateLimiter).to receive(:throttled?)
          .with(:oauth_client_id_metadata_document_registration_by_ip, scope: { ip: '127.0.0.1' }).and_return(true)
      end

      it 'returns 429 without fetching the document', :aggregate_failures do
        get '/oauth/authorize', params: authorization_params

        expect(response).to have_gitlab_http_status(:too_many_requests)
        expect(response.headers['Retry-After']).to eq(1.hour.to_i.to_s)
        expect(document_request).not_to have_been_requested
      end
    end

    context 'when the user is signed out' do
      before do
        stub_current_organization(organization)
        sign_out(user)
      end

      it 'sends the user to sign in without fetching the document', :aggregate_failures do
        get '/oauth/authorize', params: authorization_params

        expect(response.location).to end_with(new_user_session_path)
        expect(document_request).not_to have_been_requested
      end
    end

    shared_examples 'a request that does not register the client' do
      it 'neither fetches the document nor creates an application', :aggregate_failures do
        get '/oauth/authorize', params: authorization_params

        expect(document_request).not_to have_been_requested
        expect(created_application).to be_nil
      end
    end

    context 'when the user has not confirmed their email' do
      before do
        sign_in(create(:user, :unconfirmed, organizations: [organization]))
      end

      it_behaves_like 'a request that does not register the client'
    end

    %i[blocked banned deactivated].each do |state|
      context "when a #{state} user still has a session" do
        before do
          sign_in(create(:user, state, organizations: [organization]))
        end

        it_behaves_like 'a request that does not register the client'
      end
    end

    context 'when the user must set up two-factor authentication' do
      before do
        stub_application_setting(require_two_factor_authentication: true)
      end

      it_behaves_like 'a request that does not register the client'
    end

    context 'when the organization is in maintenance mode' do
      before do
        organization.start_maintenance(maintenance_reason: 'legal')
        organization.confirm_maintenance
      end

      it_behaves_like 'a request that does not register the client'
    end
  end

  context 'when the client_id uses http' do
    let(:client_id) { 'http://client.example.com/oauth/client.json' }

    it 'does not resolve the URL on authorization' do
      get '/oauth/authorize', params: authorization_params

      expect(response.body).to include('Client authentication failed due to unknown client')
    end

    it 'does not resolve the URL on token exchange', :aggregate_failures do
      exchange(authorization_code_with_uid, client_id: client_id)

      expect(response).to have_gitlab_http_status(:unauthorized)
      expect(json_response['error']).to eq('invalid_client')
    end
  end

  context 'when dynamic client registration is disabled' do
    before do
      stub_application_setting(dynamic_client_registration_enabled: false)
    end

    it 'still issues an access token' do
      exchange(authorization_code)

      expect(response).to have_gitlab_http_status(:ok)
    end

    it 'rejects an unknown code without the dynamic client registration message', :aggregate_failures do
      exchange('unknown-code')

      expect(response).to have_gitlab_http_status(:unauthorized)
      expect(json_response['error']).to eq('invalid_client')
      expect(json_response['error_description']).not_to include('dynamic client registration')
    end
  end

  context 'when the oauth_client_id_metadata_documents feature flag is disabled' do
    before do
      stub_feature_flags(oauth_client_id_metadata_documents: false)
    end

    it 'does not resolve the URL on authorization' do
      get '/oauth/authorize', params: authorization_params

      expect(response.body).to include('Client authentication failed due to unknown client')
    end

    it 'does not resolve the URL on token exchange', :aggregate_failures do
      code = authorization_code_with_uid

      exchange(code)

      expect(response).to have_gitlab_http_status(:unauthorized)
      expect(json_response['error']).to eq('invalid_client')
    end
  end
end
