# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Search::Zoekt::SkipWalHealthIndicator, feature_category: :global_search do
  let(:worker_class) do
    Class.new do
      def self.name
        'DummyZoektWorker'
      end

      include ApplicationWorker
      include Search::Zoekt::SkipWalHealthIndicator

      defer_on_database_health_signal :gitlab_main, [:zoekt_tasks], 10.minutes
    end
  end

  describe 'INDICATORS' do
    it 'is the default indicators without WriteAheadLog' do
      expect(described_class::INDICATORS).to match_array(
        Gitlab::Database::HealthStatus::DEFAULT_INDICATORS - [Gitlab::Database::HealthStatus::Indicators::WriteAheadLog]
      )
    end
  end

  describe '.skip_wal_health_indicator' do
    it 'rejects an unknown group' do
      expect { worker_class.skip_wal_health_indicator(:unknown) }
        .to raise_error(ArgumentError, 'Unknown group: :unknown')
    end
  end

  describe '.database_health_check_attrs' do
    subject(:attrs) { worker_class.database_health_check_attrs }

    context 'when the worker declares no group' do
      it 'keeps the default indicators' do
        expect(attrs).to include(gitlab_schema: :gitlab_main, tables: [:zoekt_tasks], indicators: nil)
      end
    end

    context 'when the worker declares the indexing group' do
      before do
        worker_class.skip_wal_health_indicator(:indexing)
      end

      it 'skips the WriteAheadLog indicator and keeps the other attributes' do
        expect(attrs).to include(
          gitlab_schema: :gitlab_main, tables: [:zoekt_tasks], delay_by: 10.minutes,
          indicators: described_class::INDICATORS
        )
      end

      context 'when the worker sets its own indicators' do
        let(:worker_class) do
          Class.new do
            def self.name
              'DummyZoektWorker'
            end

            include ApplicationWorker
            include Search::Zoekt::SkipWalHealthIndicator

            defer_on_database_health_signal :gitlab_main, [], 10.minutes,
              indicators: Gitlab::Database::HealthStatus::GLOBAL_INDICATORS
          end
        end

        it 'skips only the WriteAheadLog indicator from them' do
          expect(attrs[:indicators]).to eq(
            Gitlab::Database::HealthStatus::GLOBAL_INDICATORS - [Gitlab::Database::HealthStatus::Indicators::WriteAheadLog]
          )
        end
      end

      context 'when zoekt_indexing_skip_wal_health_check is disabled' do
        before do
          stub_feature_flags(zoekt_indexing_skip_wal_health_check: false)
        end

        it 'keeps the default indicators' do
          expect(attrs).to include(indicators: nil)
        end
      end

      context 'when the worker does not defer on database health' do
        let(:worker_class) do
          Class.new do
            def self.name
              'DummyZoektWorker'
            end

            include ApplicationWorker
            include Search::Zoekt::SkipWalHealthIndicator
          end
        end

        it 'returns nil and does not defer on database health', :aggregate_failures do
          expect(attrs).to be_nil
          expect(worker_class.defer_on_database_health_signal?).to be(false)
        end
      end
    end

    context 'when the worker declares the rollout group' do
      before do
        worker_class.skip_wal_health_indicator(:rollout)
      end

      it 'skips the WriteAheadLog indicator' do
        expect(attrs).to include(indicators: described_class::INDICATORS)
      end

      context 'when zoekt_rollout_skip_wal_health_check is disabled' do
        before do
          stub_feature_flags(zoekt_rollout_skip_wal_health_check: false)
        end

        it 'keeps the default indicators' do
          expect(attrs).to include(indicators: nil)
        end
      end
    end
  end
end
