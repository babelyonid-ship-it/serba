# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::Metrics::DependencyFirewallSlis, :prometheus, feature_category: :dependency_firewall do
  def counts(name)
    ::Prometheus::Client.registry.get(name)&.values.to_h.transform_values(&:get)
  end

  describe '.initialize_slis!' do
    before do
      described_class.initialize_slis!
    end

    it 'creates every ecosystem, outcome and endpoint at zero' do
      expected = Security::DependencyFirewall::EvaluatePackageService::ECOSYSTEMS
        .product(%w[allowed warned blocked failed], %w[evaluate evaluate_cache])
        .to_h { |ecosystem, outcome, endpoint| [{ ecosystem: ecosystem, outcome: outcome, endpoint: endpoint }, 0.0] }

      expect(counts(:gitlab_dependency_firewall_evaluations_total)).to eq(expected)
    end

    it 'creates every cache check outcome at zero, reused or not' do
      expect(counts(:gitlab_dependency_firewall_cache_evaluations_total)).to eq(
        { outcome: 'allowed', cached: 'true' } => 0.0,
        { outcome: 'allowed', cached: 'false' } => 0.0,
        { outcome: 'warned', cached: 'true' } => 0.0,
        { outcome: 'warned', cached: 'false' } => 0.0,
        { outcome: 'blocked', cached: 'true' } => 0.0,
        { outcome: 'blocked', cached: 'false' } => 0.0
      )
    end
  end

  describe '.record_evaluation' do
    it 'counts the evaluation under its ecosystem, outcome and endpoint' do
      described_class.record_evaluation(ecosystem: 'npm', outcome: :blocked, endpoint: 'evaluate')

      expect(counts(:gitlab_dependency_firewall_evaluations_total))
        .to eq({ ecosystem: 'npm', outcome: 'blocked', endpoint: 'evaluate' } => 1.0)
    end
  end

  describe '.record_cache_evaluation' do
    it 'counts the cache check under its outcome and whether the verdict was reused' do
      described_class.record_cache_evaluation(outcome: :warned, cached: true)

      expect(counts(:gitlab_dependency_firewall_cache_evaluations_total))
        .to eq({ outcome: 'warned', cached: 'true' } => 1.0)
    end
  end

  it 'is enabled on Puma, where the evaluate endpoints run' do
    allow(Gitlab::Runtime).to receive(:puma?).and_return(true)

    expect(Gitlab::Metrics::SliConfig.enabled_slis).to include(described_class)
  end
end
