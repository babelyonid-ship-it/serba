# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Govern::PolicyEngine::TriggerVocabulary, feature_category: :security_policy_management do
  let(:settings_change) { 'project.before_settings_update' }
  let(:tool_call) { 'ai_agent.before_tool_call' }

  context 'when policy-platform serves the policies' do
    it 'answers from the platform vocabulary, which has no tool-call trigger', :aggregate_failures do
      expect(described_class.current).to eq(Govern::PolicyPlatform::Vocabulary::Triggers)
      expect(described_class.known?(settings_change)).to be(true)
      expect(described_class.gate?(settings_change)).to be(true)
      expect(described_class.known?(tool_call)).to be(false)
      expect(described_class.gate?(tool_call)).to be(false)
    end
  end

  context 'when the store serves the policies' do
    before do
      stub_feature_flags(policy_store_on_policy_platform: false)
    end

    it 'answers from the store vocabulary, which keeps the tool-call trigger', :aggregate_failures do
      expect(described_class.current).to eq(Gitlab::PolicyStore::Triggers)
      expect(described_class.known?(settings_change)).to be(true)
      expect(described_class.gate?(settings_change)).to be(true)
      expect(described_class.known?(tool_call)).to be(true)
      expect(described_class.gate?(tool_call)).to be(true)
    end
  end

  it 'does not know an unlisted trigger' do
    expect(described_class.known?('project.unknown')).to be(false)
  end
end
