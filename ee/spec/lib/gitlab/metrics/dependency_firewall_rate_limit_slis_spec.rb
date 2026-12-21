# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::Metrics::DependencyFirewallRateLimitSlis, :prometheus, :clean_gitlab_redis_rate_limiting,
  feature_category: :dependency_firewall do
  let(:checks_total) { Labkit::RateLimit::Metrics.checks_total }
  let(:labels) { { rate_limiter: 'applimiter_dependency_firewall_evaluation', matched: 'true', error: 'false' } }
  let(:allow_series) { labels.merge(action: 'allow') }
  let(:block_series) { labels.merge(action: 'block') }

  def series_values
    checks_total.values.transform_values(&:get)
  end

  describe '.initialize_slis!' do
    it 'creates the allow and block series of the evaluation limiter at zero' do
      described_class.initialize_slis!

      expect(series_values).to eq(allow_series => 0, block_series => 0)
    end

    describe 'with the labels a real check of the limiter emits' do
      let(:scope) { { project: build_stubbed(:project), ci_pipeline: nil, user: build_stubbed(:user) } }

      before do
        described_class.initialize_slis!
      end

      it 'increments the pre-created allow series when the check is under the limit' do
        ::Gitlab::ApplicationRateLimiter.throttled?(:dependency_firewall_evaluation, scope: scope)

        expect(series_values).to eq(allow_series => 1, block_series => 0)
      end

      it 'increments the pre-created block series when the check is over the limit' do
        limit = ::Gitlab::ApplicationRateLimiter::LabkitAdapter::SupportedRateLimits.limit_for(:dependency_firewall_evaluation)

        ::Gitlab::ApplicationRateLimiter.throttled?(:dependency_firewall_evaluation, scope: scope, cost: limit + 1)

        expect(series_values).to eq(allow_series => 0, block_series => 1)
      end
    end
  end

  it 'is enabled on Puma, where the evaluate API runs' do
    allow(Gitlab::Runtime).to receive(:puma?).and_return(true)

    expect(Gitlab::Metrics::SliConfig.enabled_slis).to include(described_class)
  end
end
