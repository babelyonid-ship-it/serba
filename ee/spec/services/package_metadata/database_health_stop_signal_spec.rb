# frozen_string_literal: true

require 'spec_helper'

RSpec.describe PackageMetadata::DatabaseHealthStopSignal, feature_category: :software_composition_analysis do
  describe '#stop?' do
    subject(:signal) { described_class.new(lease, 10.seconds, 5.seconds, tables: tables) }

    let(:lease) { instance_double(Gitlab::ExclusiveLease, ttl: 10) }
    let(:tables) { %w[pm_published_versions pm_snapshot_years] }
    let(:health) { :normal }

    before do
      allow(Gitlab::Database::HealthStatus).to receive(:evaluate) { [health_signal(health)] }
    end

    def health_signal(state)
      signal_class = state == :stop ? Gitlab::Database::HealthStatus::Signals::Stop : Gitlab::Database::HealthStatus::Signals::Normal
      signal_class.new(Gitlab::Database::HealthStatus::Indicators::WalRate, reason: state.to_s)
    end

    context 'when the database is healthy' do
      it 'checks the tables on the PMDB connection and does not stop', :aggregate_failures do
        expect(signal.stop?).to be(false)
        expect(signal).to have_attributes(stop_reason: nil, stop_indicator: nil)
        expect(Gitlab::Database::HealthStatus).to have_received(:evaluate).with(
          an_object_having_attributes(tables: tables, connection: PackageMetadata::ApplicationRecord.connection,
            status_checker: have_attributes(id: nil, job_class_name: described_class.name)))
      end
    end

    context 'when the database is unhealthy' do
      let(:health) { :stop }

      it 'stops and keeps stopping without checking again', :aggregate_failures do
        expect(signal.stop?).to be(true)
        expect(signal.stop?).to be(true)
        expect(signal).to have_attributes(stop_reason: 'database_health', stop_indicator: 'wal_rate')
        expect(Gitlab::Database::HealthStatus).to have_received(:evaluate).once
      end

      context 'when the time budget runs out after the database stop' do
        it 'keeps the first reason' do
          signal.stop?
          allow(lease).to receive(:ttl).and_return(0)

          expect { signal.stop? }.not_to change { [signal.stop_reason, signal.stop_indicator] }
        end
      end
    end

    context 'when sync_package_versions_database_writes has never been set', :clean_gitlab_redis_feature_flag,
      stub_feature_flags: false do
      it 'logs and stops without checking the database health', :aggregate_failures do
        allow(Gitlab::AppJsonLogger).to receive(:info)

        expect([signal.stop?, signal.stop?]).to eq([true, true])
        expect(signal).to have_attributes(stop_reason: 'database_writes_disabled', stop_indicator: nil)
        expect(Gitlab::Database::HealthStatus).not_to have_received(:evaluate)
        expect(Gitlab::AppJsonLogger).to have_received(:info).with(
          hash_including(Labkit::Fields::CLASS_NAME => described_class.name, phase: 'database_writes_disabled')).once
      end
    end

    context 'when sync_package_versions_database_writes is disabled during the run', :request_store,
      :clean_gitlab_redis_feature_flag, stub_feature_flags: false do
      before do
        Feature.enable(:sync_package_versions_database_writes)
        allow(Gitlab::Metrics::System).to receive(:monotonic_time).and_return(100.0, 160.0)
      end

      it 'sees the flip at the next check', :aggregate_failures do
        expect(signal.stop?).to be(false)

        Thread.new { Feature.disable(:sync_package_versions_database_writes) }.join

        expect(signal.stop?).to be(true)
      end
    end

    context 'when the time budget is spent' do
      let(:lease) { instance_double(Gitlab::ExclusiveLease, ttl: 4) }

      it 'stops without checking the database health', :aggregate_failures do
        expect(signal.stop?).to be(true)
        expect(signal).to have_attributes(stop_reason: 'time_budget', stop_indicator: nil)
        expect(Gitlab::Database::HealthStatus).not_to have_received(:evaluate)
      end
    end

    context 'when checked again within CHECK_INTERVAL' do
      before do
        allow(Gitlab::Metrics::System).to receive(:monotonic_time).and_return(100.0, 159.0)
      end

      it 'reuses the last answer', :aggregate_failures do
        allow(Gitlab::Database::HealthStatus).to receive(:evaluate)
          .and_return([health_signal(:normal)], [health_signal(:stop)])

        expect([signal.stop?, signal.stop?]).to eq([false, false])
        expect(Gitlab::Database::HealthStatus).to have_received(:evaluate).once
      end
    end

    context 'when checked again after CHECK_INTERVAL' do
      before do
        allow(Gitlab::Metrics::System).to receive(:monotonic_time).and_return(100.0, 160.0)
      end

      it 'checks the database health again', :aggregate_failures do
        allow(Gitlab::Database::HealthStatus).to receive(:evaluate)
          .and_return([health_signal(:normal)], [health_signal(:stop)])

        expect([signal.stop?, signal.stop?]).to eq([false, true])
        expect(Gitlab::Database::HealthStatus).to have_received(:evaluate).twice
      end
    end
  end

  describe '#report_stop' do
    subject(:signal) { described_class.new(lease, 10.seconds, 5.seconds, tables: %w[pm_published_versions]) }

    let(:lease) { instance_double(Gitlab::ExclusiveLease, ttl: 10) }

    before do
      allow(Gitlab::Database::HealthStatus).to receive(:evaluate).and_return([
        Gitlab::Database::HealthStatus::Signals::Stop.new(Gitlab::Database::HealthStatus::Indicators::WalRate,
          reason: 'stop')
      ])
    end

    it 'yields nothing before a stop' do
      expect { |block| signal.report_stop(&block) }.not_to yield_control
    end

    it 'yields the reason and indicator once after a stop', :aggregate_failures do
      signal.stop?

      expect { |block| signal.report_stop(&block) }.to yield_with_args('database_health', 'wal_rate')
      expect { |block| signal.report_stop(&block) }.not_to yield_control
    end
  end
end
