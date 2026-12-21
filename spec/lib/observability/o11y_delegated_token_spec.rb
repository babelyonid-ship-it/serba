# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Observability::O11yDelegatedToken, feature_category: :observability do
  using RSpec::Parameterized::TableSyntax

  let_it_be(:user) { create(:user) }

  let(:o11y_settings) do
    instance_double(Observability::GroupO11ySetting, o11y_service_url: 'https://tenant.gitlab-o11y.com')
  end

  def decode(token)
    JWT.decode(
      token,
      Doorkeeper::OpenidConnect.signing_key.public_key,
      true,
      { algorithm: Doorkeeper::OpenidConnect.signing_algorithm.to_s }
    )
  end

  describe '.encode' do
    subject(:token) { described_class.encode(user: user, o11y_settings: o11y_settings) }

    let(:claims) { decode(token).first }
    let(:header) { decode(token).last }

    it 'signs the token with the OpenID Connect key used for the BFF id_token' do
      expect(header).to include('kid' => Doorkeeper::OpenidConnect.signing_key.kid, 'typ' => 'JWT')
    end

    it 'binds the token to the user, the instance, and the MCP purpose', :freeze_time do
      expect(claims).to include(
        'iss' => Gitlab.config.gitlab.url,
        'sub' => user.id.to_s,
        'aud' => 'gitlab-o11y-delegated',
        'iat' => Time.current.to_i,
        'exp' => 60.seconds.from_now.to_i,
        'email' => user.email,
        'https://gitlab.org/claims/o11y/purpose' => 'mcp',
        'https://gitlab.org/claims/o11y/instance' => 'https://tenant.gitlab-o11y.com'
      )
    end

    it 'does not carry a role claim' do
      expect(claims).not_to have_key(Observability::O11yBffSession::O11Y_ROLE_CLAIM)
    end

    it 'uses a fresh jti for each token' do
      second = described_class.encode(user: user, o11y_settings: o11y_settings)

      expect(claims['jti']).not_to eq(decode(second).first['jti'])
    end

    describe 'email_verified claim' do
      where(:user_traits, :email_verified) do
        []             | true
        [:unconfirmed] | false
      end

      with_them do
        let(:user) { create(:user, *user_traits) }

        it { expect(claims['email_verified']).to be(email_verified) }
      end
    end
  end
end
