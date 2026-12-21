# frozen_string_literal: true

require 'spec_helper'

# Database health back pressure end to end on real .tar.zst fixtures: while the health indicators
# say stop, the sync writes no versions and moves no year or cursor, and it resumes once they recover.
RSpec.describe PackageMetadata::PackageVersionSyncService, :use_clean_rails_memory_store_caching,
  feature_category: :software_composition_analysis do
  include_context 'with a fake package versions PDS'

  let(:snapshot_until) { 1_764_000_000 }
  let(:health_checks) { [] }

  around do |example|
    travel_to(Time.utc(2026, 12, 1, 12)) { example.run }
  end

  before do
    allow(described_class).to receive_messages(start_year: 2025, end_year: 2025)
    stub_const('PackageMetadata::DatabaseHealthStopSignal::CHECK_INTERVAL', 0)
    # A real signal, so the health check runs; its time budget never runs out here.
    allow(PackageMetadata::DatabaseHealthStopSignal).to receive(:new).and_call_original
    database_health(:normal)
  end

  def year_2025_shards
    [
      shard(0, version_line('a', '1.0.0', 1_740_000_000)),
      shard(1, version_line('b', '1.0.0', 1_740_000_000)),
      shard(2, version_line('c', '1.0.0', 1_740_000_000))
    ]
  end

  # @param states [Array<Symbol>] :normal or :stop for each health check in turn; the last one repeats
  def database_health(*states)
    allow(Gitlab::Database::HealthStatus).to receive(:evaluate) do |context|
      health_checks << context
      state = states.size > 1 ? states.shift : states.first
      signal_class = state == :stop ? Gitlab::Database::HealthStatus::Signals::Stop : Gitlab::Database::HealthStatus::Signals::Normal
      [signal_class.new(Gitlab::Database::HealthStatus::Indicators::WalRate, reason: "WAL rate #{state}")]
    end
  end

  shared_examples 'the database health back pressure' do
    it 'checks the health of the database holding the PMDB tables', :aggregate_failures do
      run_sync

      expect(health_checks.first).to have_attributes(tables: %w[pm_published_versions pm_snapshot_years])
      expect(health_checks.first.connection.load_balancer.name).to eq(Gitlab::Database.has_config?(:pm) ? :pm : :main)
    end

    it 'writes no versions and moves no year or cursor while the database is unhealthy', :aggregate_failures do
      database_health(:stop)

      run_sync

      expect(PackageMetadata::PublishedVersion.count).to eq(0)
      expect(year_states).to eq(2025 => 'pending')
      expect(cursor).to be_nil
      expect(shard_reads).to be_empty

      database_health(:normal)
      run_sync

      expect(year_states).to eq(2025 => 'done')
      expect(stored_dates.keys).to eq([%w[a 1.0.0], %w[b 1.0.0], %w[c 1.0.0]])
      expect(cursor.sequence).to eq(snapshot_until)
    end

    it 'stops at the next shard when the database turns unhealthy mid-year, keeping the committed shard',
      :aggregate_failures do
      database_health(:normal, :normal, :normal, :stop)

      run_sync

      expect(PackageMetadata::SnapshotYear.find_by(year: 2025)).to have_attributes(state: 'loading', chunk: 0)
      expect(stored_dates.keys).to eq([%w[a 1.0.0]])
      expect(cursor).to be_nil

      database_health(:normal)
      run_sync

      expect(year_states).to eq(2025 => 'done')
      expect(stored_dates.keys).to eq([%w[a 1.0.0], %w[b 1.0.0], %w[c 1.0.0]])
    end
  end

  shared_examples 'the database health back pressure on deltas' do
    it 'applies no delta and keeps the cursor while the database is unhealthy', :aggregate_failures do
      run_sync
      pds_deltas['npm'] = [{ delta: snapshot_until + 100, lines: [version_line('a', '1.0.0', 1_740_000_100)] }]
      database_health(:stop)
      downloads.clear

      run_sync

      expect(stored_dates[%w[a 1.0.0]]).to eq(1_740_000_000)
      expect(cursor.sequence).to eq(snapshot_until)
      expect(downloads).to be_empty

      database_health(:normal)
      run_sync

      expect(stored_dates[%w[a 1.0.0]]).to eq(1_740_000_100)
      expect(cursor.sequence).to eq(snapshot_until + 100)
    end
  end

  shared_examples 'a run that stopped early' do |reason:, indicator:, position:|
    it 'logs the stop once and counts it once', :aggregate_failures do
      expect { run_sync }.to change { stopped_count(reason, indicator) }.by(1)

      expect(stop_logs).to contain_exactly(hash_including(event: 'package_version_sync', stop_reason: reason,
        stop_indicator: indicator, batch_id: be_present, **position))
      expect(phases).not_to include('years_completed')
    end
  end

  shared_examples 'a run that did not stop' do
    it 'logs years_completed and counts no stop', :aggregate_failures do
      run_sync

      expect(phases).to include('years_completed')
      expect(stop_logs).to be_empty
      expect(::Prometheus::Client.registry.get(:gitlab_package_versions_sync_stopped_total)&.values.to_h)
        .to be_empty
    end
  end

  def stopped_count(reason, indicator)
    ::Prometheus::Client.registry.get(:gitlab_package_versions_sync_stopped_total)
      &.get(reason: reason, indicator: indicator || 'none').to_i
  end

  def info_logs
    @info_logs ||= []
  end

  def phases
    info_logs.pluck(:phase)
  end

  def stop_logs
    info_logs.select { |payload| payload[:phase] == 'stopped_early' }
  end

  context 'with pds storage' do
    let(:pds_years) { { 'npm' => [year_entry(2025, snapshot_until, year_2025_shards)] } }

    before do
      stub_registries('npm')
    end

    def shard_reads
      downloads
    end

    it_behaves_like 'the database health back pressure'
    it_behaves_like 'the database health back pressure on deltas'

    describe 'recording why a run stopped early', :prometheus do
      before do
        allow(Gitlab::AppJsonLogger).to receive(:info).and_wrap_original do |original, payload|
          info_logs << payload if payload.is_a?(Hash)
          original.call(payload)
        end
      end

      context 'when the database turns unhealthy mid-year' do
        before do
          database_health(:normal, :normal, :normal, :stop)
        end

        it_behaves_like 'a run that stopped early', reason: 'database_health', indicator: 'wal_rate',
          position: { purl_type: 'npm', year: 2025, shard_index: 1 }

        it 'logs the year step progress under years_stopped' do
          run_sync

          expect(info_logs).to include(hash_including(phase: 'years_stopped', purl_type: 'npm', shards_loaded: 1,
            years_finished: 0))
        end
      end

      context 'when the database turns unhealthy between two years' do
        let(:pds_years) do
          { 'npm' => [
            year_entry(2025, snapshot_until, [shard(0, version_line('a', '1.0.0', 1_740_000_000))]),
            year_entry(2024, snapshot_until, [shard(0, version_line('b', '1.0.0', 1_710_000_000))])
          ] }
        end

        before do
          allow(described_class).to receive_messages(start_year: 2024, end_year: 2025)
          database_health(:normal, :normal, :normal, :stop)
        end

        it_behaves_like 'a run that stopped early', reason: 'database_health', indicator: 'wal_rate',
          position: { purl_type: 'npm', year: 2024 }
      end

      context 'when sync_package_versions_database_writes is disabled' do
        before do
          # The signal calls Feature.reset, which drops stub_feature_flags stubs.
          allow(Feature).to receive(:enabled?).and_call_original
          allow(Feature).to receive(:enabled?).with(:sync_package_versions_database_writes, :instance)
            .and_return(false)
        end

        it_behaves_like 'a run that stopped early', reason: 'database_writes_disabled', indicator: nil,
          position: { purl_types: ['npm'] }
      end

      context 'when the time budget is spent' do
        before do
          allow(lease).to receive(:ttl).and_return(0)
        end

        it_behaves_like 'a run that stopped early', reason: 'time_budget', indicator: nil,
          position: { purl_types: ['npm'] }
      end

      context 'when the database turns unhealthy during the deltas' do
        before do
          run_sync
          pds_deltas['npm'] = [{ delta: snapshot_until + 100, lines: [version_line('a', '1.0.0', 1_740_000_100)] }]
          database_health(:stop)
          info_logs.clear
        end

        it_behaves_like 'a run that stopped early', reason: 'database_health', indicator: 'wal_rate',
          position: { purl_types: ['npm'] }
      end

      context 'when PDS halts the year step before the database turns unhealthy' do
        let(:all_answers) { { 'npm' => -> { http_response(400, 'bad purl_type') } } }

        before do
          allow(described_class).to receive_messages(start_year: 2024, end_year: 2025)
          database_health(:normal, :normal, :stop)
        end

        it_behaves_like 'a run that did not stop'
      end

      context 'when the run finishes its due years' do
        it_behaves_like 'a run that did not stop'
      end
    end
  end

  context 'with offline storage' do
    include_context 'with a vendored package versions folder'

    before do
      vendor_year(year_entry(2025, snapshot_until, year_2025_shards))
    end

    it_behaves_like 'the database health back pressure'
  end
end
