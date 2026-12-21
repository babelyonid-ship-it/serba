# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Govern::PolicyPlatform, feature_category: :security_policy_management do
  using RSpec::Parameterized::TableSyntax

  let(:organization) { build_stubbed(:organization) }

  describe '.enabled?' do
    it 'is false when disabled' do
      stub_config(policy_platform: { enabled: false, address: 'localhost:8080', secure: false })

      expect(described_class.enabled?).to be(false)
    end

    it 'follows the configured value' do
      stub_config(policy_platform: { enabled: true, address: 'localhost:8080', secure: false })

      expect(described_class.enabled?).to be(true)
    end
  end

  describe '.serving?' do
    it 'is true when the policy_store_on_policy_platform feature flag is enabled' do
      expect(described_class.serving?).to be(true)
    end

    context 'when the policy_store_on_policy_platform feature flag is disabled' do
      before do
        stub_feature_flags(policy_store_on_policy_platform: false)
      end

      it 'is false' do
        expect(described_class.serving?).to be(false)
      end
    end
  end

  describe '.available?' do
    where(:flag_enabled, :platform_enabled, :available) do
      false | false | true
      false | true  | true
      true  | false | false
      true  | true  | true
    end

    with_them do
      before do
        stub_feature_flags(policy_store_on_policy_platform: flag_enabled)
        stub_config(policy_platform: { enabled: platform_enabled, address: 'localhost:8080', secure: false })
      end

      it { expect(described_class.available?).to be(available) }
    end
  end

  describe '.address' do
    it 'returns the configured address' do
      stub_config(policy_platform: { enabled: true, address: 'policy.example.com:443', secure: true })

      expect(described_class.address).to eq('policy.example.com:443')
    end
  end

  describe '.secure?' do
    it 'is true when configured secure' do
      stub_config(policy_platform: { enabled: true, address: 'policy.example.com:443', secure: true })

      expect(described_class.secure?).to be(true)
    end

    it 'is false only when explicitly disabled' do
      stub_config(policy_platform: { enabled: true, address: 'localhost:8080', secure: false })

      expect(described_class.secure?).to be(false)
    end

    it 'defaults to true when the key is absent so the channel never falls back to plaintext' do
      stub_config(policy_platform: { enabled: true, address: 'localhost:8080' })

      expect(described_class.secure?).to be(true)
    end
  end

  describe '.endpoint' do
    it 'names the address over https when secure' do
      stub_config(policy_platform: { enabled: true, address: 'policy.example.com:443', secure: true })

      expect(described_class.endpoint).to eq('https://policy.example.com:443')
    end

    it 'names the address over http when not secure' do
      stub_config(policy_platform: { enabled: true, address: 'localhost:8080', secure: false })

      expect(described_class.endpoint).to eq('http://localhost:8080')
    end
  end

  describe '.client' do
    it 'builds a client for the organization', :aggregate_failures do
      expect(described_class::Client).to receive(:new).with(organization: organization, user: nil).and_call_original

      expect(described_class.client(organization)).to be_a(described_class::Client)
    end

    it 'builds a client acting for the given user' do
      user = build_stubbed(:user)

      expect(described_class::Client).to receive(:new).with(organization: organization, user: user)

      described_class.client(organization, user: user)
    end
  end

  describe '.policy_name' do
    it 'names the policy inside the organization by its UUID' do
      id = '0198c0de-7a1b-7c2d-8e3f-000000000002'

      expect(described_class.policy_name(organization, id))
        .to eq("organizations/#{organization.uuid}/policies/#{id}")
    end
  end

  describe '.shared_organization?' do
    where(:default_organization, :isolated, :shared) do
      true  | true  | true
      true  | false | false
      false | true  | false
    end

    with_them do
      it 'is true only for the default organization where its tenants are isolated' do
        allow(organization).to receive(:default?).and_return(default_organization)
        stub_saas_features(policy_store_default_organization_isolation: isolated)

        expect(described_class.shared_organization?(organization)).to be(shared)
      end
    end
  end
end
