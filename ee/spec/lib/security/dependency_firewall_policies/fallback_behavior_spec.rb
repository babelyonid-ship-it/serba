# frozen_string_literal: true

require 'fast_spec_helper'

RSpec.describe Security::DependencyFirewallPolicies::FallbackBehavior, feature_category: :dependency_firewall do
  describe '#action_for' do
    subject(:fallback_behavior) do
      described_class.new({ version_unknown: 'warn', age_unknown: 'block', evaluation_failed: 'allow' })
    end

    it 'returns the configured action for a case that is set', :aggregate_failures do
      expect(fallback_behavior.action_for(:version_unknown)).to eq('warn')
      expect(fallback_behavior.action_for(:age_unknown)).to eq('block')
      expect(fallback_behavior.action_for(:evaluation_failed)).to eq('allow')
    end

    it 'returns the default action for a case that is not set' do
      expect(fallback_behavior.action_for(:package_unknown)).to eq('allow')
      expect(fallback_behavior.action_for(:license_unknown)).to eq('allow')
    end

    context 'when fallback_behavior is nil' do
      subject(:fallback_behavior) { described_class.new(nil) }

      where(:fallback_case, :action) do
        [
          [:package_unknown, 'allow'],
          [:version_unknown, 'allow'],
          [:license_unknown, 'allow'],
          [:age_unknown, 'allow'],
          [:evaluation_failed, 'block']
        ]
      end

      with_them do
        it 'returns the default action' do
          expect(fallback_behavior.action_for(fallback_case)).to eq(action)
        end
      end
    end

    context 'with an unknown case' do
      it 'raises KeyError' do
        expect { fallback_behavior.action_for(:fail) }.to raise_error(KeyError)
      end
    end
  end
end
