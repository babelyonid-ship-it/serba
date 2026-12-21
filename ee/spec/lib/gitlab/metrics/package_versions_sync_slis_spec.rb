# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::Metrics::PackageVersionsSyncSlis, :prometheus, feature_category: :software_composition_analysis do
  def stopped_counts
    ::Prometheus::Client.registry.get(:gitlab_package_versions_sync_stopped_total)&.values.to_h.transform_values(&:get)
  end

  describe '.initialize_slis!' do
    # A series that first appears at 1 reads 0 in increase(), so a new pod's first stop would be lost.
    it 'creates every reason and indicator at zero' do
      described_class.initialize_slis!

      expect(stopped_counts).to eq(
        { reason: 'time_budget', indicator: 'none' } => 0.0,
        { reason: 'database_writes_disabled', indicator: 'none' } => 0.0,
        { reason: 'database_health', indicator: 'autovacuum_active_on_table' } => 0.0,
        { reason: 'database_health', indicator: 'write_ahead_log' } => 0.0,
        { reason: 'database_health', indicator: 'patroni_apdex' } => 0.0,
        { reason: 'database_health', indicator: 'wal_rate' } => 0.0
      )
    end
  end

  describe '.record_stop' do
    it 'counts the stop under its reason and indicator' do
      described_class.record_stop(reason: 'database_health', indicator: 'wal_rate')

      expect(stopped_counts).to eq({ reason: 'database_health', indicator: 'wal_rate' } => 1.0)
    end

    it 'counts a stop with no indicator as none' do
      described_class.record_stop(reason: 'time_budget', indicator: nil)

      expect(stopped_counts).to eq({ reason: 'time_budget', indicator: 'none' } => 1.0)
    end
  end

  describe '.indicator_label' do
    it 'names a health indicator in snake case' do
      expect(described_class.indicator_label(Gitlab::Database::HealthStatus::Indicators::WriteAheadLog))
        .to eq('write_ahead_log')
    end
  end

  it 'is enabled on Sidekiq, where the sync runs' do
    allow(Gitlab::Runtime).to receive(:sidekiq?).and_return(true)

    expect(Gitlab::Metrics::SliConfig.enabled_slis).to include(described_class)
  end
end
