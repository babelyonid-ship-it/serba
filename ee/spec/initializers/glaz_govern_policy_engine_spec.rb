# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'glaz_govern_policy_engine initializer', feature_category: :security_policy_management do
  subject(:run_initializer) { load Rails.root.join('ee/config/initializers/glaz_govern_policy_engine.rb') }

  let(:engine_class) { Gitlab::Glaz::GovernPolicyEngine }

  before do
    allow(Rails.application.config).to receive(:to_prepare).and_yield
  end

  after do
    engine_class.policy_platform_endpoint = nil
  end

  it 'points the shared engine at the Policy Platform when it is enabled' do
    stub_config(policy_platform: { enabled: true, address: 'policy.example.com:443', secure: true })

    run_initializer

    expect(Gitlab::Glaz.govern_policy_engine.endpoint).to eq('https://policy.example.com:443')
  end

  it 'leaves the shared engine without a store when the Policy Platform is disabled' do
    stub_config(policy_platform: { enabled: false, address: 'policy.example.com:443', secure: true })

    run_initializer

    expect(Gitlab::Glaz.govern_policy_engine.endpoint).to be_nil
  end

  context 'when the enabled Policy Platform has an address GLAZ refuses' do
    before do
      engine_class.policy_platform_endpoint = 'https://policy.example.com:443'
      stub_config(policy_platform: { enabled: true, address: 'user:s3cret@policy.example.com/api', secure: true })
    end

    it 'boots with no store and logs the error without the address', :aggregate_failures do
      expect(Gitlab::AppLogger).to receive(:error).with(
        message: 'GLAZ policy engine cannot use the Policy Platform, so it has no store',
        Labkit::Fields::ERROR_TYPE => 'ArgumentError',
        Labkit::Fields::ERROR_MESSAGE => a_string_matching(/endpoint must be/)
          .and(satisfy { |text| text.exclude?('s3cret') })
      )

      expect { run_initializer }.not_to raise_error
      expect(Gitlab::Glaz.govern_policy_engine.endpoint).to be_nil
    end
  end

  context 'when the store client for the enabled Policy Platform cannot start' do
    before do
      stub_config(policy_platform: { enabled: true, address: 'policy.example.com:443', secure: true })
      allow(engine_class).to receive(:new).and_call_original
      allow(engine_class).to receive(:new).with(endpoint: 'https://policy.example.com:443')
        .and_raise(RuntimeError, 'policy store client could not set up TLS')
    end

    it 'boots with no store and logs the error', :aggregate_failures do
      expect(Gitlab::AppLogger).to receive(:error).with(
        message: 'GLAZ policy engine cannot use the Policy Platform, so it has no store',
        Labkit::Fields::ERROR_TYPE => 'RuntimeError',
        Labkit::Fields::ERROR_MESSAGE => 'policy store client could not set up TLS'
      )

      expect { run_initializer }.not_to raise_error
      expect(Gitlab::Glaz.govern_policy_engine.endpoint).to be_nil
    end
  end
end
