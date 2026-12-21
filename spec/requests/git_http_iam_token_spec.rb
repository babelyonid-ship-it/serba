# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Git HTTP with an IAM access token', feature_category: :system_access do
  include GitHttpHelpers
  include LfsHttpHelpers
  include_context 'with IAM authentication setup'

  let_it_be(:user) { create(:user) }
  let_it_be(:project) { create(:project, :private, developers: user) }

  let(:iam_jwt_token) do
    create_iam_access_token(user: user, scopes: %w[read_repository], issuer: iam_issuer, private_key: private_key,
      kid: kid)
  end

  let(:sample_object) do
    { 'oid' => '91eff75a492a3ed0dfcb544d7f31326bc4014c8551849c192fd1e48d4dd2c897', 'size' => 1575078 }
  end

  let(:retry_after) { Authn::Tokens::IamOauthToken::REVOCATION_CHECK_RETRY_AFTER_SECONDS.to_s }

  before do
    stub_feature_flags(iam_svc_oauth: user)
  end

  shared_examples 'an unavailable authentication response' do
    it 'returns 503 with Retry-After and no Basic challenge', :aggregate_failures do
      expect(response).to have_gitlab_http_status(:service_unavailable)
      expect(response.headers['Retry-After']).to eq(retry_after)
      expect(response.headers['X-GitLab-Custom-Error']).to eq('1')
      expect(response.headers).not_to have_key('Www-Authenticate')
    end
  end

  context 'when IAM cannot answer the revocation check' do
    before do
      stub_iam_revocation_check_failure
    end

    context 'when cloning' do
      before do
        clone_get("#{project.full_path}.git", user: 'oauth2', password: iam_jwt_token)
      end

      it_behaves_like 'an unavailable authentication response'
    end

    context 'when password authentication for Git is off' do
      before do
        stub_application_setting(password_authentication_enabled_for_git: false)
        clone_get("#{project.full_path}.git", user: 'oauth2', password: iam_jwt_token)
      end

      it_behaves_like 'an unavailable authentication response'
    end

    context 'with an LFS batch request' do
      before do
        stub_lfs_setting(enabled: true)
        headers = { 'Authorization' => ActionController::HttpAuthentication::Basic.encode_credentials('oauth2',
          iam_jwt_token) }
        post_lfs_json(batch_url(project), download_body(sample_object), headers)
      end

      it_behaves_like 'an unavailable authentication response'
    end

    context 'when the token expired within the JWT leeway' do
      let(:iam_jwt_token) do
        create_iam_access_token(user: user, scopes: %w[read_repository], expires_at: 10.seconds.ago,
          issuer: iam_issuer, private_key: private_key, kid: kid)
      end

      before do
        clone_get("#{project.full_path}.git", user: 'oauth2', password: iam_jwt_token)
      end

      it 'returns 401' do
        expect(response).to have_gitlab_http_status(:unauthorized)
      end
    end
  end

  context 'when IAM reports the token revoked' do
    before do
      stub_iam_revocation_check(revoked: true)
      clone_get("#{project.full_path}.git", user: 'oauth2', password: iam_jwt_token)
    end

    it 'returns 401' do
      expect(response).to have_gitlab_http_status(:unauthorized)
    end
  end
end
