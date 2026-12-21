# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Access after all personal access tokens of a user are revoked', feature_category: :system_access do
  include HttpBasicAuthHelpers
  include LfsHttpHelpers

  let_it_be(:user) { create(:user, :with_namespace) }
  let_it_be(:other_user) { create(:user, :with_namespace) }
  let_it_be(:owner) { create(:user) }
  let_it_be(:project) { create(:project, :small_repo, :private, developers: [user, other_user]) }

  let(:scopes) { [:read_api] }
  # Created on first use: some scopes are only available once the example has enabled their feature.
  let(:token) { create_token(user) }

  before do
    stub_const('Authn::PersonalAccessTokens::RevokeAllForUserService::BATCH_REST', 0)
  end

  def create_token(token_owner, *traits)
    create(:personal_access_token, *traits, user: token_owner, scopes: scopes)
  end

  def private_token(token)
    { 'PRIVATE-TOKEN' => token.token }
  end

  def basic_auth(token)
    basic_auth_header(token.user.username, token.token)
  end

  def query_current_user(headers = {})
    post '/api/graphql', params: { query: '{ currentUser { id } }' }, headers: headers
  end

  def revoke_all
    response = Authn::PersonalAccessTokens::RevokeAllForUserService.new(user, current_user: owner).execute

    expect(response).to be_success
  end

  # Requires the caller to define `send_request(token)`, which performs a request authenticated with the token.
  shared_examples 'a surface that refuses a revoked token' do
    it 'accepts the token before the revoke and refuses it after', :aggregate_failures do
      send_request(token)
      expect(response).to have_gitlab_http_status(:ok)

      revoke_all

      send_request(token)
      expect(response).to have_gitlab_http_status(:unauthorized)
    end

    it 'still accepts the token of another user' do
      token
      other_token = create_token(other_user)

      revoke_all

      send_request(other_token)
      expect(response).to have_gitlab_http_status(:ok)
    end
  end

  describe 'the REST API' do
    let(:scopes) { [:read_user] }

    context 'with the PRIVATE-TOKEN header' do
      def send_request(token)
        get '/api/v4/user', headers: private_token(token)
      end

      it_behaves_like 'a surface that refuses a revoked token'

      it 'still accepts an impersonation token of the user' do
        impersonation_token = create_token(user, :impersonation)

        revoke_all

        send_request(impersonation_token)
        expect(response).to have_gitlab_http_status(:ok)
      end

      it 'accepts a token the user creates after the revoke' do
        revoke_all

        send_request(create_token(user))
        expect(response).to have_gitlab_http_status(:ok)
      end
    end

    context 'with the Authorization header' do
      def send_request(token)
        get '/api/v4/user', headers: { 'Authorization' => "Bearer #{token.token}" }
      end

      it_behaves_like 'a surface that refuses a revoked token'
    end

    context 'with the private_token parameter' do
      def send_request(token)
        get '/api/v4/user', params: { private_token: token.token }
      end

      it_behaves_like 'a surface that refuses a revoked token'
    end

    context 'with the access_token parameter' do
      def send_request(token)
        get '/api/v4/user', params: { access_token: token.token }
      end

      it_behaves_like 'a surface that refuses a revoked token'
    end
  end

  describe 'the token information endpoint' do
    def send_request(token)
      get '/api/v4/personal_access_tokens/self', headers: private_token(token)
    end

    it_behaves_like 'a surface that refuses a revoked token'
  end

  describe 'rotating a revoked token' do
    let(:scopes) { [:api] }

    it 'is refused and creates no token' do
      token
      revoke_all

      expect { post '/api/v4/personal_access_tokens/self/rotate', headers: private_token(token) }
        .not_to change { PersonalAccessToken.count }
      expect(response).to have_gitlab_http_status(:unauthorized)
    end
  end

  describe 'GraphQL' do
    def send_request(token)
      query_current_user(private_token(token))
    end

    it_behaves_like 'a surface that refuses a revoked token'

    it 'resolves the user before the revoke' do
      send_request(token)

      expect(json_response.dig('data', 'currentUser', 'id')).to eq(user.to_global_id.to_s)
    end
  end

  describe 'the MCP server' do
    let(:scopes) { [:mcp] }

    before do
      stub_application_setting(instance_level_ai_beta_features_enabled: true)
    end

    def send_request(token)
      post '/api/v4/mcp', headers: { 'Authorization' => "Bearer #{token.token}" },
        params: { jsonrpc: '2.0', method: 'initialize', id: '1', params: { protocolVersion: '2025-06-18' } }
    end

    it_behaves_like 'a surface that refuses a revoked token'
  end

  describe 'Git over HTTPS' do
    let(:scopes) { [:read_repository] }

    def send_request(token)
      get "/#{project.full_path}.git/info/refs", params: { service: 'git-upload-pack' }, headers: basic_auth(token)
    end

    it_behaves_like 'a surface that refuses a revoked token'

    context 'when the instance is west of UTC and the token expires on the UTC date' do
      let(:utc_date) { 2.days.from_now.utc.to_date }

      around do |example|
        Time.use_zone('America/Los_Angeles') { travel_to(utc_date.in_time_zone('UTC').change(hour: 2)) { example.run } }
      end

      it 'accepts the token, which the API already refuses, before the revoke and refuses it after',
        :aggregate_failures do
        token = create(:personal_access_token, user: user, scopes: scopes, expires_at: utc_date)

        expect(token).to be_expired
        send_request(token)
        expect(response).to have_gitlab_http_status(:ok)

        revoke_all

        send_request(token)
        expect(response).to have_gitlab_http_status(:unauthorized)
      end
    end
  end

  describe 'LFS over HTTPS' do
    let(:scopes) { [:read_repository] }

    before do
      stub_lfs_setting(enabled: true)
    end

    def send_request(token)
      post_lfs_json(batch_url(project), request_body('download', { 'oid' => 'a' * 64, 'size' => 1 }),
        basic_auth(token))
    end

    it_behaves_like 'a surface that refuses a revoked token'
  end

  describe 'the container registry token endpoint' do
    let(:scopes) { [:read_registry] }

    before do
      stub_container_registry_config(enabled: true)
      allow(Auth::ContainerRegistryAuthenticationService)
        .to receive(:new).and_return(instance_double(Auth::ContainerRegistryAuthenticationService, execute: {}))
    end

    def send_request(token)
      get '/jwt/auth', params: { service: 'container_registry' }, headers: basic_auth(token)
    end

    it_behaves_like 'a surface that refuses a revoked token'
  end

  describe 'the dependency proxy token endpoint' do
    let(:scopes) { [:read_registry, :write_registry] }

    before do
      stub_container_registry_config(enabled: true)
      stub_config(dependency_proxy: { enabled: true })
    end

    def send_request(token)
      get '/jwt/auth', params: { service: 'dependency_proxy' }, headers: basic_auth(token)
    end

    it_behaves_like 'a surface that refuses a revoked token'
  end

  describe 'a package registry' do
    let_it_be(:package) { create(:pypi_package, project: project) }

    before do
      stub_config(packages: { enabled: true })
    end

    def send_request(token)
      get "/api/v4/projects/#{project.id}/packages/pypi/simple/#{package.name}", headers: basic_auth(token)
    end

    it_behaves_like 'a surface that refuses a revoked token'
  end

  describe 'Terraform state' do
    let_it_be(:state_project) { create(:project, :private, maintainers: [user, other_user]) }
    let_it_be(:state) { create(:terraform_state, :with_version, project: state_project) }

    let(:scopes) { [:api] }

    before do
      stub_terraform_state_object_storage
    end

    def send_request(token)
      get "/api/v4/projects/#{state_project.id}/terraform/state/#{state.name}", headers: basic_auth(token)
    end

    it_behaves_like 'a surface that refuses a revoked token'
  end

  describe 'a feed requested with a token' do
    def send_request(token)
      get '/dashboard/work_items.atom', params: { private_token: token.token, assignee_username: token.user.username }
    end

    it_behaves_like 'a surface that refuses a revoked token'
  end

  describe 'the web session of the user' do
    it 'stays signed in' do
      sign_in(user)
      revoke_all

      query_current_user

      expect(json_response.dig('data', 'currentUser', 'id')).to eq(user.to_global_id.to_s)
    end
  end
end
