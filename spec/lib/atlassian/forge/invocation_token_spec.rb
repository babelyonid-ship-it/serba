# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Atlassian::Forge::InvocationToken, feature_category: :integrations do
  let(:rsa_key) { OpenSSL::PKey::RSA.new(2048) }
  let(:kid) { 'forge-test-kid' }
  let(:audience) { 'ari:cloud:ecosystem::app/00000000-0000-0000-0000-000000000000' }

  let(:claims) do
    {
      iss: described_class::ISSUER,
      aud: audience,
      exp: 1.hour.from_now.to_i,
      principal: 'jira-account-id-123',
      app: {
        id: audience,
        installationId: 'forge-installation-id',
        module: { type: 'jira:adminPage', key: 'gitlab-configuration' }
      },
      context: { cloudId: 'jira-cloud-id-abc', siteUrl: 'https://example.atlassian.net' }
    }
  end

  let(:raw_token) { JWT.encode(claims, rsa_key, described_class::ALGORITHM, { kid: kid }) }
  let(:jwks_client) { instance_double(Atlassian::Forge::JwksClient) }

  let(:exp_leeway) { 0 }

  subject(:token) do
    described_class.new(raw_token, audience: audience, exp_leeway: exp_leeway, jwks_client: jwks_client)
  end

  before do
    allow(jwks_client).to receive(:verification_key_for).with(kid).and_return(rsa_key.public_key)
  end

  describe '#valid? and claim accessors' do
    it 'verifies the signature and exposes the claims', :aggregate_failures do
      expect(token).to be_valid
      expect(token).to have_attributes(
        installation_id: 'forge-installation-id',
        cloud_id: 'jira-cloud-id-abc',
        site_url: 'https://example.atlassian.net',
        app_id: audience,
        module_type: 'jira:adminPage',
        module_key: 'gitlab-configuration',
        principal: 'jira-account-id-123'
      )
    end
  end

  describe 'invalid tokens' do
    context 'with a tampered signature' do
      let(:other_key) { OpenSSL::PKey::RSA.new(2048) }
      let(:raw_token) { JWT.encode(claims, other_key, described_class::ALGORITHM, { kid: kid }) }

      it { is_expected.not_to be_valid }
    end

    context 'when expired', :freeze_time do
      let(:claims) { super().merge(exp: 1.hour.ago.to_i) }

      it 'is invalid and logs the age and audience of the token', :aggregate_failures do
        expect(Gitlab::IntegrationsLogger).to receive(:info).with({
          Labkit::Fields::CLASS_NAME => described_class.name, 'integration' => 'JiraConnect',
          'message' => 'Forge invocation token expired', 'expired_duration_s' => 3600.0, 'aud' => audience
        })
        expect(Gitlab::ErrorTracking).not_to receive(:track_exception)

        expect(token).not_to be_valid
      end
    end

    context 'when expired a second ago without a leeway', :freeze_time do
      let(:claims) { super().merge(exp: 1.second.ago.to_i) }

      before do
        allow(Gitlab::IntegrationsLogger).to receive(:info)
      end

      it { is_expected.not_to be_valid }
    end

    context 'with the leeway' do
      let(:exp_leeway) { described_class::EXP_LEEWAY_SECONDS }

      context 'when expired within the leeway', :freeze_time do
        let(:claims) { super().merge(exp: (described_class::EXP_LEEWAY_SECONDS - 1).seconds.ago.to_i) }

        it { is_expected.to be_valid }
      end

      context 'when expired past the leeway', :freeze_time do
        let(:claims) { super().merge(exp: described_class::EXP_LEEWAY_SECONDS.seconds.ago.to_i) }

        before do
          allow(Gitlab::IntegrationsLogger).to receive(:info)
        end

        it { is_expected.not_to be_valid }
      end
    end

    context 'with the wrong issuer' do
      let(:claims) { super().merge(iss: 'someone-else') }

      it { is_expected.not_to be_valid }
    end

    context 'with the wrong audience' do
      let(:claims) { super().merge(aud: 'ari:cloud:ecosystem::app/other') }

      it { is_expected.not_to be_valid }
    end

    context 'when audience verification is disabled (blank audience)' do
      subject(:token) { described_class.new(raw_token, audience: nil, jwks_client: jwks_client) }

      let(:claims) { super().merge(aud: 'ari:cloud:ecosystem::app/anything') }

      it 'still verifies signature, issuer and expiry but skips audience' do
        expect(token).to be_valid
      end
    end

    context 'when the signing key is unknown' do
      before do
        allow(jwks_client).to receive(:verification_key_for)
          .and_raise(Atlassian::Forge::JwksClient::KeyNotFoundError)
        allow(Gitlab::ErrorTracking).to receive(:track_exception)
      end

      it { is_expected.not_to be_valid }
    end

    context 'when the token is not a JWT' do
      let(:raw_token) { 'not-a-jwt' }

      it { is_expected.not_to be_valid }
    end
  end

  describe '.verified' do
    before do
      stub_application_setting(jira_forge_app_id: audience)
      allow(Atlassian::Forge::JwksClient).to receive(:new).and_return(jwks_client)
    end

    it 'returns the token for a valid FIT' do
      expect(described_class.verified(raw_token)).to have_attributes(installation_id: 'forge-installation-id')
    end

    context 'when the FIT expired a few seconds ago', :freeze_time do
      let(:claims) { super().merge(exp: 10.seconds.ago.to_i) }

      before do
        allow(Gitlab::IntegrationsLogger).to receive(:info)
      end

      it 'accepts it only when the caller asks for the leeway', :aggregate_failures do
        expect(described_class.verified(raw_token)).to be_nil
        expect(described_class.verified(raw_token, exp_leeway: described_class::EXP_LEEWAY_SECONDS)).to be_present
      end
    end

    it 'returns nil for a FIT issued to another app' do
      stub_application_setting(jira_forge_app_id: 'ari:cloud:ecosystem::app/11111111-1111-1111-1111-111111111111')
      allow(Gitlab::ErrorTracking).to receive(:track_exception)

      expect(described_class.verified(raw_token)).to be_nil
    end

    context 'when the setting holds several Forge app ids' do
      let(:other_app_id) { 'ari:cloud:ecosystem::app/11111111-1111-1111-1111-111111111111' }

      it 'returns the token for a FIT issued to any of them' do
        stub_application_setting(jira_forge_app_id: "#{other_app_id},\n#{audience}")

        expect(described_class.verified(raw_token, require_audience: true)).to be_present
      end

      it 'returns nil for a FIT issued to none of them' do
        stub_application_setting(
          jira_forge_app_id: "#{other_app_id}, ari:cloud:ecosystem::app/22222222-2222-2222-2222-222222222222"
        )
        allow(Gitlab::ErrorTracking).to receive(:track_exception)

        expect(described_class.verified(raw_token, require_audience: true)).to be_nil
      end
    end

    context 'when the setting holds only separators' do
      before do
        stub_application_setting(jira_forge_app_id: ' , ')
      end

      it 'falls back to the configured forge_app_id' do
        stub_config(jira_connect: { forge_app_id: audience })

        expect(described_class.verified(raw_token, require_audience: true)).to be_present
      end

      it 'returns nil when the audience is required and nothing is configured' do
        stub_config(jira_connect: { forge_app_id: nil })

        expect(described_class.verified(raw_token, require_audience: true)).to be_nil
      end
    end

    context 'when no Forge app id is configured' do
      before do
        stub_application_setting(jira_forge_app_id: nil)
        stub_config(jira_connect: { forge_app_id: nil })
      end

      it 'skips the audience check by default' do
        expect(described_class.verified(raw_token)).to be_present
      end

      it 'returns nil when the audience is required' do
        expect(described_class.verified(raw_token, require_audience: true)).to be_nil
      end
    end

    context 'with a FIT of the Marketplace app' do
      let(:audience) { described_class::MARKETPLACE_APP_IDS.first }

      before do
        stub_application_setting(jira_forge_app_id: nil, jira_connect_proxy_url: 'https://gitlab.com')
        stub_config(jira_connect: { forge_app_id: nil })
      end

      it 'accepts it when the admin set the Jira Connect proxy URL' do
        expect(described_class.verified(raw_token, require_audience: true)).to be_present
      end

      context 'when it is the Gov Cloud app' do
        let(:audience) { described_class::MARKETPLACE_APP_IDS.last }

        it 'accepts it when the admin set the Jira Connect proxy URL' do
          expect(described_class.verified(raw_token, require_audience: true)).to be_present
        end
      end

      it 'accepts it when the proxy URL has a trailing slash' do
        stub_application_setting(jira_connect_proxy_url: 'https://gitlab.com/')

        expect(described_class.verified(raw_token, require_audience: true)).to be_present
      end

      it 'refuses it without the proxy URL' do
        stub_application_setting(jira_connect_proxy_url: nil)

        expect(described_class.verified(raw_token, require_audience: true)).to be_nil
      end

      it 'refuses it when the proxy URL names another instance' do
        stub_application_setting(jira_connect_proxy_url: 'https://proxy.example.com')

        expect(described_class.verified(raw_token, require_audience: true)).to be_nil
      end

      it 'refuses it when the Forge app id setting names another app' do
        stub_application_setting(jira_forge_app_id: 'ari:cloud:ecosystem::app/11111111-1111-1111-1111-111111111111')
        allow(Gitlab::ErrorTracking).to receive(:track_exception)

        expect(described_class.verified(raw_token, require_audience: true)).to be_nil
      end
    end

    it 'returns nil without a key lookup for a bearer that is not a FIT', :aggregate_failures do
      expect(described_class.verified(JWT.encode({ iss: 'client-key' }, 'secret', 'HS256'))).to be_nil
      expect(described_class.verified(nil)).to be_nil
      expect(described_class.verified('not-a-jwt')).to be_nil
      expect(jwks_client).not_to have_received(:verification_key_for)
    end
  end
end
