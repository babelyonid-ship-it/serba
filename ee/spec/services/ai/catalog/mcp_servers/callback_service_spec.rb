# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ai::Catalog::McpServers::CallbackService, feature_category: :workflow_catalog do
  let_it_be(:mcp_server) { create(:ai_catalog_mcp_server, :with_oauth) }
  let_it_be(:user) { create(:user) }

  let(:code) { 'auth-code-123' }
  let(:redirect_uri) { 'https://gitlab.example.com/oauth/mcp_connectors/callback' }
  let(:expires_at_unix) { 1.hour.from_now.to_i }
  let(:access_token) do
    instance_double(OAuth2::AccessToken, token: 'access-token', refresh_token: 'refresh-token',
      expires_at: expires_at_unix)
  end

  let(:auth_code) { instance_double(OAuth2::Strategy::AuthCode, get_token: access_token) }
  let(:oauth_client) { instance_double(OAuth2::Client, auth_code: auth_code) }
  let(:registration) { instance_double(::Gitlab::Oauth::DynamicRegistrationClient) }

  let(:code_verifier) { nil }
  let(:expected_team_id) { nil }

  subject(:result) do
    described_class.new(
      mcp_server: mcp_server,
      current_user: user,
      code: code,
      redirect_uri: redirect_uri,
      code_verifier: code_verifier,
      expected_team_id: expected_team_id
    ).execute
  end

  before do
    allow(::Gitlab::Oauth::DynamicRegistrationClient).to receive(:new).and_return(registration)
    allow(OAuth2::Client).to receive(:new).and_return(oauth_client)
    allow(registration).to receive_messages(
      discover_auth_server_url: 'https://auth.example.com',
      discover_metadata: {
        'authorization_endpoint' => 'https://auth.example.com/oauth/authorize',
        'token_endpoint' => 'https://auth.example.com/oauth/token'
      }
    )
  end

  describe '#execute' do
    context 'when the user has no existing token' do
      it 'creates a new mcp_servers_user record' do
        expect { result }.to change { mcp_server.mcp_servers_users.count }.by(1)
      end

      it 'stores the access token, refresh token, and expires_at' do
        result

        mcp_server_user = mcp_server.mcp_servers_users.find_by_user_id(user.id)
        expect(mcp_server_user.token).to eq('access-token')
        expect(mcp_server_user.refresh_token).to eq('refresh-token')
        expect(mcp_server_user.expires_at).to be_within(1.second).of(Time.zone.at(expires_at_unix))
      end

      context 'when the access token has no expiry' do
        let(:access_token) do
          instance_double(OAuth2::AccessToken, token: 'access-token', refresh_token: 'refresh-token', expires_at: nil)
        end

        it 'stores nil for expires_at' do
          result

          mcp_server_user = mcp_server.mcp_servers_users.find_by_user_id(user.id)
          expect(mcp_server_user.expires_at).to be_nil
        end
      end

      it 'returns success' do
        expect(result).to be_success
      end

      it 'emits a mcp_server_oauth_token_stored audit event' do
        expect(::Gitlab::Audit::Auditor).to receive(:audit).with(
          hash_including(
            name: 'mcp_server_oauth_token_stored',
            author: user,
            scope: user,
            target: user,
            message: "Connected to MCP server: #{mcp_server.name}",
            additional_details: hash_including(
              mcp_server_id: mcp_server.id,
              mcp_server_name: mcp_server.name
            )
          )
        )

        result
      end

      context 'when the audit raises a StandardError' do
        let(:audit_error) { StandardError.new('audit failure') }

        before do
          allow(::Gitlab::Audit::Auditor).to receive(:audit).and_raise(audit_error)
        end

        it 'tracks the exception with error tracking' do
          expect(Gitlab::ErrorTracking).to receive(:track_exception).with(
            audit_error,
            mcp_server_id: mcp_server.id
          )

          result
        end

        it 'still returns success' do
          allow(Gitlab::ErrorTracking).to receive(:track_exception)

          expect(result).to be_success
        end
      end
    end

    context 'when the user already has a token' do
      let_it_be(:mcp_server_user) do
        create(:ai_catalog_mcp_servers_user, mcp_server: mcp_server, user: user)
      end

      it 'does not create a new record' do
        expect { result }.not_to change { mcp_server.mcp_servers_users.count }
      end

      it 'updates the existing tokens and expires_at' do
        result

        mcp_server_user.reload
        expect(mcp_server_user.token).to eq('access-token')
        expect(mcp_server_user.refresh_token).to eq('refresh-token')
        expect(mcp_server_user.expires_at).to be_within(1.second).of(Time.zone.at(expires_at_unix))
      end

      it 'returns success' do
        expect(result).to be_success
      end

      it 'emits a mcp_server_oauth_token_stored audit event on token refresh' do
        expect(::Gitlab::Audit::Auditor).to receive(:audit).with(
          hash_including(name: 'mcp_server_oauth_token_stored')
        )

        result
      end
    end

    describe 'client authentication' do
      it 'uses basic auth when the server does not list its supported methods' do
        expect(OAuth2::Client).to receive(:new).with(
          mcp_server.oauth_client_id, mcp_server.oauth_client_secret, hash_including(auth_scheme: :basic_auth)
        ).and_return(oauth_client)

        result
      end

      context 'when the server only supports client_secret_post' do
        before do
          allow(registration).to receive(:discover_metadata).and_return(
            'authorization_endpoint' => 'https://auth.example.com/oauth/authorize',
            'token_endpoint' => 'https://auth.example.com/oauth/token',
            'token_endpoint_auth_methods_supported' => ['client_secret_post']
          )
        end

        it 'sends the client credentials in the request body' do
          expect(OAuth2::Client).to receive(:new).with(
            mcp_server.oauth_client_id, mcp_server.oauth_client_secret, hash_including(auth_scheme: :request_body)
          ).and_return(oauth_client)

          result
        end
      end

      context 'when the MCP server uses the GitLab for Slack app' do
        let_it_be(:mcp_server) do
          create(:ai_catalog_mcp_server, :with_oauth,
            url: Ai::Catalog::McpServers::SlackHelper::MCP_URL, oauth_client_id: 'gitlab-slack-app-id',
            oauth_client_secret: nil)
        end

        before do
          stub_application_setting(slack_app_id: 'gitlab-slack-app-id', slack_app_secret: 'gitlab-slack-app-secret')
        end

        it 'uses the GitLab for Slack app secret from the application settings' do
          expect(OAuth2::Client).to receive(:new).with(
            'gitlab-slack-app-id', 'gitlab-slack-app-secret', anything
          ).and_return(oauth_client)

          result
        end
      end
    end

    describe 'Slack workspace of the new token' do
      let_it_be(:mcp_server) do
        create(:ai_catalog_mcp_server, :with_oauth,
          url: Ai::Catalog::McpServers::SlackHelper::MCP_URL, oauth_client_id: 'gitlab-slack-app-id')
      end

      let(:expected_team_id) { 'T123' }
      let(:token_endpoint) { 'https://slack.com/api/oauth.v2.user.access' }
      let(:token_team) { { id: 'T123' } }
      let(:auth_test_url) { 'https://slack.com/api/auth.test' }
      let(:auth_test_body) { { ok: true, team_id: 'T123' } }
      let(:auth_revoke_url) { 'https://slack.com/api/auth.revoke' }
      let(:json_headers) { { 'Content-Type' => 'application/json' } }
      let(:mismatch_message) do
        s_('SlackIntegration|Slack access was not saved because you allowed it for a different ' \
          'Slack workspace. Try again and choose the workspace you started from.')
      end

      let(:unverified_message) do
        s_('SlackIntegration|Slack access was not saved because GitLab could not check which ' \
          'Slack workspace you allowed it for.')
      end

      before do
        stub_application_setting(slack_app_id: 'gitlab-slack-app-id', slack_app_secret: 'gitlab-slack-app-secret')
        allow(OAuth2::Client).to receive(:new).and_call_original
        allow(registration).to receive(:discover_metadata).and_return(
          'authorization_endpoint' => 'https://slack.com/oauth/v2_user/authorize',
          'token_endpoint' => token_endpoint
        )
        stub_request(:post, token_endpoint).to_return(
          status: 200, headers: json_headers,
          body: {
            ok: true, access_token: 'access-token', refresh_token: 'refresh-token', expires_in: 3600, team: token_team
          }.to_json
        )
        stub_request(:post, auth_test_url)
          .with(headers: { 'Authorization' => 'Bearer access-token' })
          .to_return(status: 200, headers: json_headers, body: auth_test_body.to_json)
        stub_request(:get, auth_revoke_url)
          .to_return(status: 200, headers: json_headers, body: { ok: true, revoked: true }.to_json)
      end

      def revoke_of_the_new_token
        a_request(:get, auth_revoke_url).with(headers: { 'Authorization' => 'Bearer access-token' })
      end

      def auth_test_of_the_stored_token
        a_request(:post, auth_test_url).with(headers: { 'Authorization' => 'Bearer old-token' })
      end

      shared_examples 'stores the token' do |asks_slack:|
        it 'stores the token and audits it', :aggregate_failures do
          expect(::Gitlab::Audit::Auditor).to receive(:audit).with(
            hash_including(name: 'mcp_server_oauth_token_stored')
          )

          expect(result).to be_success
          expect(mcp_server.mcp_servers_users.find_by_user_id(user.id).token).to eq('access-token')
          expect(a_request(:post, auth_test_url)).to have_been_made.times(asks_slack ? 1 : 0)
          expect(a_request(:get, auth_revoke_url)).not_to have_been_made
        end
      end

      shared_examples 'does not store the token' do |reason:, asks_slack:|
        it 'returns an error without storing or auditing the token, and revokes it at Slack', :aggregate_failures do
          expect(::Gitlab::Audit::Auditor).not_to receive(:audit)

          expect { result }.not_to change { mcp_server.mcp_servers_users.count }

          expect(result).to be_error
          expect(result.reason).to eq(reason)
          expect(described_class::WORKSPACE_ERROR_REASONS).to include(reason)
          expect(result.message).to eq(message)
          expect(a_request(:post, auth_test_url)).to have_been_made.times(asks_slack ? 1 : 0)
          expect(revoke_of_the_new_token).to have_been_made.once
        end

        it 'logs the rejection apart from the runtime workspace check' do
          expect(Gitlab::IntegrationsLogger).to receive(:info).with(
            message: 'Slack token not stored after the MCP server OAuth callback',
            failure_reason: reason,
            slack_workspace_id: 'T123',
            token_slack_workspace_id: token_team_id
          )

          result
        end
      end

      shared_examples 'keeps the rejection when the token is not revoked' do
        it 'returns the same error, without the token in the logs', :aggregate_failures do
          logged = []
          allow(Gitlab::IntegrationsLogger).to receive(:info) { |payload| logged << payload }
          allow(Gitlab::IntegrationsLogger).to receive(:error) { |payload| logged << payload }
          allow(Gitlab::ErrorTracking).to receive(:track_exception) { |*args| logged << args }

          expect(result).to be_error
          expect(result.reason).to eq(:workspace_mismatch)
          expect(result.message).to eq(mismatch_message)
          expect(logged.to_s).not_to include('access-token')
        end
      end

      shared_examples 'does not revoke the new token' do |asks_slack_about_the_stored_token:,
        reason: :workspace_mismatch, stored_token: 'old-token'|
        it 'returns the error and leaves both tokens alone', :aggregate_failures do
          expect(result).to be_error
          expect(result.reason).to eq(reason)
          expect(mcp_server_user.reload.token).to eq(stored_token)
          expect(a_request(:get, auth_revoke_url)).not_to have_been_made
          expect(auth_test_of_the_stored_token).to have_been_made.times(asks_slack_about_the_stored_token ? 1 : 0)
        end
      end

      context 'when the token response names the expected workspace' do
        it_behaves_like 'stores the token', asks_slack: false
      end

      context 'when the token response names another workspace' do
        let(:token_team) { { id: 'T456' } }
        let(:token_team_id) { 'T456' }
        let(:message) { mismatch_message }

        it_behaves_like 'does not store the token', reason: :workspace_mismatch, asks_slack: false

        context 'when Slack does not revoke the token' do
          before do
            stub_request(:get, auth_revoke_url)
              .to_return(status: 200, headers: json_headers, body: { ok: false, error: 'invalid_auth' }.to_json)
          end

          it_behaves_like 'keeps the rejection when the token is not revoked'
        end

        context 'when Slack cannot be reached to revoke the token' do
          before do
            stub_request(:get, auth_revoke_url).to_raise(Net::ReadTimeout)
          end

          it_behaves_like 'keeps the rejection when the token is not revoked'
        end

        context 'when revoking the token raises' do
          let(:revoke_error) { StandardError.new('boom') }

          before do
            allow(Ai::Catalog::McpServers::SlackHelper).to receive(:revoke_token).and_raise(revoke_error)
          end

          it_behaves_like 'keeps the rejection when the token is not revoked'

          it 'tracks the exception' do
            expect(Gitlab::ErrorTracking).to receive(:track_exception).with(revoke_error, mcp_server_id: mcp_server.id)

            result
          end
        end

        context 'when the user already has a token' do
          let_it_be(:expires_at) { 2.hours.from_now.round }
          let_it_be_with_reload(:mcp_server_user) do
            create(:ai_catalog_mcp_servers_user, mcp_server: mcp_server, user: user,
              token: 'old-token', refresh_token: 'old-refresh-token', expires_at: expires_at)
          end

          let(:stored_token_auth_test_body) { { ok: true, team_id: 'T789' } }

          before do
            stub_request(:post, auth_test_url)
              .with(headers: { 'Authorization' => 'Bearer old-token' })
              .to_return(status: 200, headers: json_headers, body: stored_token_auth_test_body.to_json)
          end

          it 'keeps the token the user already has, and revokes the new one', :aggregate_failures do
            expect(result).to be_error

            expect(mcp_server_user.reload).to have_attributes(
              token: 'old-token', refresh_token: 'old-refresh-token', expires_at: expires_at
            )
            expect(auth_test_of_the_stored_token).to have_been_made.once
            expect(revoke_of_the_new_token).to have_been_made.once
            expect(a_request(:get, auth_revoke_url)).to have_been_made.once
          end

          context 'when that token is for the same workspace as the new one' do
            let(:stored_token_auth_test_body) { { ok: true, team_id: 'T456' } }

            it_behaves_like 'does not revoke the new token', asks_slack_about_the_stored_token: true
          end

          context 'when Slack does not say which workspace that token is for' do
            let(:stored_token_auth_test_body) { { ok: false, error: 'token_revoked' } }

            it_behaves_like 'does not revoke the new token', asks_slack_about_the_stored_token: true
          end

          context 'when Slack cannot be reached to check that token' do
            before do
              stub_request(:post, auth_test_url)
                .with(headers: { 'Authorization' => 'Bearer old-token' }).to_raise(Net::ReadTimeout)
            end

            it_behaves_like 'does not revoke the new token', asks_slack_about_the_stored_token: true
          end

          context 'when that token is the new token' do
            before do
              mcp_server_user.update!(token: 'access-token')
            end

            it_behaves_like 'does not revoke the new token',
              asks_slack_about_the_stored_token: false, stored_token: 'access-token'
          end

          context 'when Silent Mode is enabled' do
            before do
              stub_application_setting(silent_mode_enabled: true)
            end

            it 'returns the error without asking Slack or tracking an error', :aggregate_failures do
              expect(Gitlab::ErrorTracking).not_to receive(:track_exception)

              expect(result).to be_error
              expect(result.reason).to eq(:workspace_mismatch)
              expect(result.message).to eq(mismatch_message)
              expect(auth_test_of_the_stored_token).not_to have_been_made
              expect(a_request(:get, auth_revoke_url)).not_to have_been_made
            end
          end
        end
      end

      context 'when the token response does not name a workspace' do
        let(:token_team) { nil }

        context 'when Slack says the token is for the expected workspace' do
          it_behaves_like 'stores the token', asks_slack: true
        end

        context 'when Slack says the token is for another workspace' do
          let(:auth_test_body) { { ok: true, team_id: 'T456' } }
          let(:token_team_id) { 'T456' }
          let(:message) { mismatch_message }

          it_behaves_like 'does not store the token', reason: :workspace_mismatch, asks_slack: true
        end

        context 'when Slack does not say which workspace the token is for' do
          let(:auth_test_body) { { ok: false, error: 'invalid_auth' } }
          let(:token_team_id) { nil }
          let(:message) { unverified_message }

          it_behaves_like 'does not store the token', reason: :workspace_unverified, asks_slack: true

          context 'when the user already has a token' do
            let_it_be_with_reload(:mcp_server_user) do
              create(:ai_catalog_mcp_servers_user, mcp_server: mcp_server, user: user, token: 'old-token')
            end

            it_behaves_like 'does not revoke the new token',
              asks_slack_about_the_stored_token: false, reason: :workspace_unverified
          end
        end
      end

      context 'when the token response names something that is not a workspace' do
        let(:token_team) { { id: 'E0123ABCD' } }

        it_behaves_like 'stores the token', asks_slack: true
      end

      context 'without an expected workspace' do
        let(:expected_team_id) { nil }

        it_behaves_like 'stores the token', asks_slack: false
      end

      context 'when the MCP server is at the Slack MCP URL with another Slack app' do
        before do
          stub_application_setting(slack_app_id: 'other-slack-app-id')
        end

        it_behaves_like 'stores the token', asks_slack: false
      end

      context 'when the MCP server is not Slack' do
        let_it_be(:mcp_server) { create(:ai_catalog_mcp_server, :with_oauth) }

        it_behaves_like 'stores the token', asks_slack: false
      end
    end

    context 'when a code_verifier is provided (PKCE)' do
      let(:code_verifier) { 'pkce-verifier-value' }

      it 'passes the code_verifier to the token exchange' do
        expect(auth_code).to receive(:get_token).with(
          code, redirect_uri: redirect_uri, code_verifier: code_verifier
        ).and_return(access_token)

        result
      end
    end

    context 'when no code_verifier is provided' do
      it 'does not include code_verifier in the token exchange' do
        expect(auth_code).to receive(:get_token).with(
          code, redirect_uri: redirect_uri
        ).and_return(access_token)

        result
      end
    end

    context 'when token exchange fails' do
      before do
        fake_response = instance_double(Faraday::Response, headers: {}, body: '', status: 401)
        allow(auth_code).to receive(:get_token).and_raise(
          OAuth2::Error.new(OAuth2::Response.new(fake_response))
        )
      end

      it 'returns an error' do
        expect(result).to be_error
        expect(result.message).to include('Failed to connect to MCP server')
      end

      it 'does not create a mcp_servers_user record' do
        expect { result }.not_to change { mcp_server.mcp_servers_users.count }
      end
    end

    context 'when storing the token fails' do
      before do
        allow(mcp_server.mcp_servers_users).to receive(:create).and_return(
          instance_double(Ai::Catalog::McpServersUser, persisted?: false)
        )
      end

      it 'returns an error' do
        expect(result).to be_error
        expect(result.message).to eq('Failed to store token')
      end

      it 'does not emit an audit event' do
        expect(::Gitlab::Audit::Auditor).not_to receive(:audit)

        result
      end
    end

    describe 'requesting the token from the token endpoint' do
      let(:token_endpoint) { 'https://auth.example.com/oauth/token' }
      let(:internal_endpoint) { 'http://127.0.0.1:9200/oauth/token' }
      let(:token_response) do
        {
          status: 200,
          headers: { 'Content-Type' => 'application/json' },
          body: { access_token: 'access-token', refresh_token: 'refresh-token', expires_in: 3600 }.to_json
        }
      end

      before do
        allow(OAuth2::Client).to receive(:new).and_call_original
        allow(registration).to receive(:discover_metadata).and_return(
          'authorization_endpoint' => 'https://auth.example.com/oauth/authorize',
          'token_endpoint' => token_endpoint
        )
      end

      shared_examples 'a blocked token request' do
        it 'returns an error without requesting the internal address', :aggregate_failures do
          expect { result }.not_to change { mcp_server.mcp_servers_users.count }

          expect(result).to be_error
          expect(result.message).to include('Failed to connect to MCP server')
          expect(a_request(:any, internal_endpoint)).not_to have_been_made
        end
      end

      context 'when the token endpoint is public' do
        before do
          stub_dns(token_endpoint, ip_address: '93.184.216.34', port: 443)
          stub_request(:post, token_endpoint).to_return(token_response)
        end

        it 'stores the token', :aggregate_failures do
          expect(result).to be_success
          expect(mcp_server.mcp_servers_users.find_by_user_id(user.id).token).to eq('access-token')
        end

        context 'when the token endpoint redirects to an internal address' do
          before do
            stub_request(:post, token_endpoint).to_return(status: 307, headers: { 'Location' => internal_endpoint })
          end

          it_behaves_like 'a blocked token request'
        end

        context 'when the token endpoint times out' do
          before do
            stub_request(:post, token_endpoint).to_timeout
          end

          it 'returns an error' do
            expect(result).to be_error
          end
        end
      end

      context 'when the token endpoint is internal' do
        let(:token_endpoint) { internal_endpoint }

        it_behaves_like 'a blocked token request'

        context 'when local requests are allowed' do
          before do
            stub_application_setting(allow_local_requests_from_web_hooks_and_services: true)
            stub_request(:post, token_endpoint).to_return(token_response)
          end

          it 'stores the token' do
            expect(result).to be_success
          end
        end
      end
    end
  end
end
