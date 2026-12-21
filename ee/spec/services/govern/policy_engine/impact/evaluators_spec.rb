# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Govern::PolicyEngine::Impact::Evaluators, feature_category: :security_policy_management do
  describe '.for' do
    let_it_be(:organization) { create(:organization) }

    let(:setting_rule) do
      { 'type' => 'setting_validation', 'value' => { 'setting' => 'visibility', 'value' => 'private' } }
    end

    let(:violation_details) { [{ path: 'project.settings.visibility', expected: 'private' }] }

    def saved_policy(rules, violation_details: self.violation_details)
      Gitlab::PolicyStore::Policy.new(
        id: 1, organization_id: organization.id, name: 'Saved policy', rules: rules,
        trigger_type: 'project.scheduled_settings_drift_check', violation_details: violation_details
      )
    end

    it 'returns the settings evaluator for a saved policy of setting_validation rules' do
      expect(described_class.for(saved_policy([setting_rule, setting_rule]))).to be_a(described_class::Settings)
    end

    it 'returns nil for a rule kind without a host-side evaluator' do
      expect(described_class.for(saved_policy([{ 'type' => 'custom', 'value' => 'package governance' }]))).to be_nil
    end

    it 'returns nil for a rule set that mixes kinds' do
      rules = [setting_rule, { 'type' => 'custom', 'value' => 'package governance' }]

      expect(described_class.for(saved_policy(rules))).to be_nil
    end

    it 'returns nil for a policy saved without violation details' do
      [nil, []].each do |missing|
        expect(described_class.for(saved_policy([setting_rule], violation_details: missing))).to be_nil
      end
    end

    it 'returns nil for a rule that is not an object' do
      expect(described_class.for(saved_policy(['package governance']))).to be_nil
    end
  end

  describe '.unsupported_reason' do
    let(:setting_rule) { { 'type' => 'setting_validation', 'value' => { 'setting' => 'visibility' } } }
    let(:custom_rule) { { 'type' => 'custom', 'value' => 'package governance' } }

    it 'is nil for a rule set an evaluator serves' do
      expect(described_class.unsupported_reason([setting_rule, setting_rule])).to be_nil
    end

    it 'names a kind without a host-side evaluator' do
      expect(described_class.unsupported_reason([custom_rule])).to eq(:unsupported_rule_type)
    end

    it 'names a set that mixes kinds, even when one of them has an evaluator' do
      expect(described_class.unsupported_reason([setting_rule, custom_rule])).to eq(:mixed_rule_types)
    end

    it 'treats a rule that is not an object as a kind of its own' do
      expect(described_class.unsupported_reason(['package governance'])).to eq(:unsupported_rule_type)
    end
  end
end
