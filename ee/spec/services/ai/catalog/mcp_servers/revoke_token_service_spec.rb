# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ai::Catalog::McpServers::RevokeTokenService, feature_category: :workflow_catalog do
  let_it_be(:mcp_server) { create(:ai_catalog_mcp_server, :with_oauth) }
  let_it_be(:user) { create(:user) }

  let(:registration) { instance_double(::Gitlab::Oauth::DynamicRegistrationClient) }
  let(:logger) { Ai::Catalog::Logger.build }

  subject(:result) do
    described_class.new(mcp_server: mcp_server, current_user: user).execute
  end

  before do
    allow(Ai::Catalog::Logger).to receive(:build).and_return(logger)
    allow(::Gitlab::Oauth::DynamicRegistrationClient).to receive(:new).and_return(registration)
    allow(registration).to receive(:discover_metadata).and_return({})
  end

  describe '#execute' do
    context 'when the user has no connection record' do
      it 'returns an error' do
        expect(result).to be_error
        expect(result.message).to eq('No connection found for this MCP server')
      end
    end

    context 'when the user has a connection record' do
      let_it_be(:mcp_server_user) do
        create(:ai_catalog_mcp_servers_user, mcp_server: mcp_server, user: user, token: 'access-token')
      end

      it 'returns success' do
        expect(result).to be_success
      end

      it 'destroys the connection record' do
        expect { result }.to change { Ai::Catalog::McpServersUser.count }.by(-1)
      end

      context 'when destroy fails' do
        before do
          allow_next_found_instance_of(Ai::Catalog::McpServersUser) do |instance|
            allow(instance).to receive(:destroy).and_return(false)
          end
        end

        it 'returns an error' do
          expect(result).to be_error
          expect(result.message).to eq('Failed to disconnect from MCP server')
        end

        it 'does not remove the connection record' do
          expect { result }.not_to change { Ai::Catalog::McpServersUser.count }
        end
      end

      context 'when the provider has a revocation endpoint' do
        before do
          allow(registration).to receive(:discover_metadata).and_return(
            'revocation_endpoint' => 'https://auth.example.com/oauth/revoke'
          )
          allow(Gitlab::HTTP).to receive(:post)
        end

        it 'posts to the revocation endpoint' do
          result

          expect(Gitlab::HTTP).to have_received(:post).with(
            'https://auth.example.com/oauth/revoke',
            hash_including(body: URI.encode_www_form(token: 'access-token'))
          )
        end

        it 'returns success' do
          expect(result).to be_success
        end

        context 'when the revocation request fails' do
          before do
            allow(Gitlab::HTTP).to receive(:post).and_raise(StandardError, 'connection refused')
          end

          it 'still returns success' do
            expect(result).to be_success
          end

          it 'still destroys the local connection record' do
            expect { result }.to change { Ai::Catalog::McpServersUser.count }.by(-1)
          end

          it 'logs a warning' do
            expect(logger).to receive(:warn).with(
              hash_including(
                message: 'Failed to revoke MCP server token at provider',
                mcp_server_id: mcp_server.id,
                error_message: 'connection refused'
              )
            )

            result
          end
        end
      end

      context 'when the MCP server uses the GitLab for Slack app' do
        let_it_be(:mcp_server) do
          create(:ai_catalog_mcp_server, :with_oauth,
            url: Ai::Catalog::McpServers::SlackHelper::MCP_URL, oauth_client_id: 'gitlab-slack-app-id',
            oauth_client_secret: nil)
        end

        let_it_be(:mcp_server_user) do
          create(:ai_catalog_mcp_servers_user, mcp_server: mcp_server, user: user, token: 'xoxp-user-token')
        end

        let(:auth_revoke_url) { 'https://slack.com/api/auth.revoke' }
        let(:auth_revoke_body) { { ok: true, revoked: true } }

        before do
          stub_application_setting(slack_app_id: 'gitlab-slack-app-id')
          stub_request(:get, auth_revoke_url)
            .to_return(status: 200, headers: { 'Content-Type' => 'application/json' }, body: auth_revoke_body.to_json)
          allow(Gitlab::HTTP).to receive(:post)
        end

        shared_examples 'still disconnects' do
          it 'still returns success and destroys the local connection record', :aggregate_failures do
            expect { result }.to change { Ai::Catalog::McpServersUser.count }.by(-1)
            expect(result).to be_success
          end
        end

        shared_examples 'still disconnects after asking Slack' do
          it_behaves_like 'still disconnects'

          it 'asks Slack to revoke the token' do
            result

            expect(WebMock).to have_requested(:get, auth_revoke_url).once
          end
        end

        it 'asks Slack to revoke the stored token, then destroys the connection record', :aggregate_failures do
          expect { result }.to change { Ai::Catalog::McpServersUser.count }.by(-1)
          expect(result).to be_success

          expect(WebMock).to have_requested(:get, auth_revoke_url)
            .with(headers: { 'Authorization' => 'Bearer xoxp-user-token' }).once
        end

        it 'skips the revocation endpoint discovery and does not send the app credentials', :aggregate_failures do
          result

          expect(registration).not_to have_received(:discover_metadata)
          expect(Gitlab::HTTP).not_to have_received(:post)
        end

        context 'when Slack does not revoke the token' do
          let(:auth_revoke_body) { { ok: false, error: 'invalid_auth' } }

          it_behaves_like 'still disconnects after asking Slack'
        end

        context 'when Slack cannot be reached' do
          before do
            stub_request(:get, auth_revoke_url).to_raise(Net::ReadTimeout)
          end

          it_behaves_like 'still disconnects after asking Slack'
        end

        context 'when revoking at Slack raises an unexpected error' do
          before do
            allow(Ai::Catalog::McpServers::SlackHelper).to receive(:revoke_token).and_raise(StandardError, 'boom')
          end

          it_behaves_like 'still disconnects'

          it 'logs a warning' do
            expect(logger).to receive(:warn).with(
              hash_including(
                message: 'Failed to revoke MCP server token at provider',
                mcp_server_id: mcp_server.id,
                error_message: 'boom'
              )
            )

            result
          end
        end

        context 'when the MCP server at the Slack MCP URL uses another Slack app' do
          before do
            stub_application_setting(slack_app_id: 'other-slack-app-id')
          end

          it 'looks for a revocation endpoint instead of asking Slack', :aggregate_failures do
            expect(result).to be_success

            expect(registration).to have_received(:discover_metadata)
            expect(WebMock).not_to have_requested(:get, auth_revoke_url)
          end
        end
      end

      context 'when the provider has no revocation endpoint' do
        before do
          allow(registration).to receive(:discover_metadata).and_return({})
        end

        it 'does not make any HTTP requests' do
          expect(Gitlab::HTTP).not_to receive(:post)

          result
        end

        it 'returns success' do
          expect(result).to be_success
        end
      end
    end
  end
end
