# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::Database::Partitioning::PartitionManager::Analyzer, feature_category: :database do
  subject(:run_analyze) do
    analyzer.run(created_partitions, analyze_tables_with_default_interval: analyze_tables_with_default_interval)
  end

  let(:analyzer) do
    context = Gitlab::Database::Partitioning::PartitionManager::Context.new(model, connection: connection)

    described_class.new(context)
  end

  let(:connection) { model.connection }
  let(:table_name) { :_test_gitlab_main_analyzer_table }
  let(:analyze_interval) { 1.week }
  let(:analyze_tables_with_default_interval) { false }
  let(:created_partitions) { [] }
  let(:last_analyzed_at) { nil }
  let(:table_analyze) { /ANALYZE \(SKIP_LOCKED\) "#{table_name}"/ }
  let(:model) do
    interval = analyze_interval
    Class.new(ApplicationRecord) do
      include PartitionedTable

      partitioned_by :partition_id,
        strategy: :ci_sliding_list,
        next_partition_if: proc { false },
        detach_partition_if: proc { false },
        analyze_interval: interval
    end
  end

  before do
    model.table_name = table_name

    connection.execute(<<~SQL)
      CREATE TABLE #{table_name} (id serial) PARTITION BY LIST (id);
      CREATE TABLE #{table_name}_1 PARTITION OF #{table_name} FOR VALUES IN (1);
    SQL

    # Statistics written inside the spec's transaction are not visible to it
    allow(connection).to receive(:select_value).and_call_original
    allow(connection).to receive(:select_value)
      .with(/pg_stat_get_last_analyze_time/).and_return(last_analyzed_at)
  end

  def executed_queries
    ActiveRecord::QueryRecorder.new { run_analyze }.occurrences.keys
  end

  shared_examples 'analyzes the partitioned table' do
    it 'analyzes the partitioned table' do
      expect(executed_queries).to include(table_analyze)
    end
  end

  shared_examples 'does not analyze the partitioned table' do
    it 'does not analyze the partitioned table' do
      expect(executed_queries).not_to include(table_analyze)
    end
  end

  describe 'analyzing the partitioned table' do
    context 'when the table has never been analyzed' do
      it_behaves_like 'analyzes the partitioned table'
    end

    context 'when the table was analyzed within the interval' do
      let(:last_analyzed_at) { Time.current - 1.day }

      it_behaves_like 'does not analyze the partitioned table'
    end

    context 'when the table was analyzed before the interval' do
      let(:last_analyzed_at) { Time.current - (analyze_interval * 2) }

      it_behaves_like 'analyzes the partitioned table'
    end

    context 'when the table has no partitions' do
      before do
        connection.execute("DROP TABLE #{table_name}_1")
      end

      it_behaves_like 'does not analyze the partitioned table'
    end

    context 'when only the partitions have been analyzed' do
      before do
        allow(connection).to receive(:select_value).and_call_original
        # vacuumdb --analyze-in-stages, run by a major upgrade, analyzes partitions but not their parent
        connection.execute("ANALYZE #{table_name}_1")
      end

      it_behaves_like 'analyzes the partitioned table'
    end

    it 'bounds the analyze transaction by the statement timeout' do
      expect(Gitlab::Database::TransactionTimeout)
        .to receive(:set).with(connection, described_class::STATEMENT_TIMEOUT, local: true)

      run_analyze
    end

    context 'when the model does not set analyze_interval' do
      let(:model) do
        Class.new(ApplicationRecord) do
          include PartitionedTable

          partitioned_by :partition_id,
            strategy: :ci_sliding_list,
            next_partition_if: proc { false },
            detach_partition_if: proc { false }
        end
      end

      it 'falls back to the conservative default analyze_interval' do
        expect(model.partitioning_strategy.analyze_interval)
          .to eq(Gitlab::Database::Partitioning::BaseStrategy::DEFAULT_ANALYZE_INTERVAL)
      end

      context 'when not syncing from the partition management worker' do
        it_behaves_like 'does not analyze the partitioned table'
      end

      context 'when syncing from the partition management worker' do
        let(:analyze_tables_with_default_interval) { true }

        it_behaves_like 'analyzes the partitioned table'

        context 'when the analyze_partitioned_tables_with_default_interval ops flag is disabled' do
          before do
            stub_feature_flags(analyze_partitioned_tables_with_default_interval: false)
          end

          it_behaves_like 'does not analyze the partitioned table'
        end
      end
    end

    context 'when the model sets an explicit analyze_interval' do
      context 'when the analyze_partitioned_tables_with_default_interval ops flag is disabled' do
        let(:analyze_tables_with_default_interval) { true }

        before do
          stub_feature_flags(analyze_partitioned_tables_with_default_interval: false)
        end

        it 'keeps the explicit interval, which the flag does not gate' do
          expect(model.partitioning_strategy.default_analyze_interval?).to be(false)
        end

        it_behaves_like 'analyzes the partitioned table'
      end
    end

    context 'when the ANALYZE fails' do
      before do
        allow(connection).to receive(:execute).and_call_original
        allow(connection).to receive(:execute).with(table_analyze)
          .and_raise(ActiveRecord::StatementInvalid, 'analyze failed')
      end

      it 'logs the failure without raising' do
        expect(Gitlab::AppLogger).to receive(:error).with(
          hash_including('message' => 'Failed to run ANALYZE on partitioned table')
        )

        expect { run_analyze }.not_to raise_error
      end
    end
  end

  describe 'analyzing the created partitions' do
    let(:created_partition_name) { "#{table_name}_2" }
    let(:created_partition_identifier) { "#{Gitlab::Database::DYNAMIC_PARTITIONS_SCHEMA}.#{created_partition_name}" }
    let(:created_partition_analyze) do
      /ANALYZE \(SKIP_LOCKED\) "#{Gitlab::Database::DYNAMIC_PARTITIONS_SCHEMA}"\."#{created_partition_name}"/
    end

    let(:created_partitions) do
      [instance_double(Gitlab::Database::Partitioning::MultipleNumericListPartition,
        partition_name: created_partition_name)]
    end

    # Recent, so the interval throttle skips the whole-table ANALYZE
    let(:last_analyzed_at) { Time.current }

    before do
      connection.execute(<<~SQL)
        CREATE TABLE #{created_partition_identifier} PARTITION OF #{table_name} FOR VALUES IN (2);
      SQL
    end

    it 'analyzes the created partition directly, bypassing the interval throttle', :aggregate_failures do
      queries = executed_queries

      expect(queries).to include(created_partition_analyze)
      expect(queries).not_to include(table_analyze)

      reltuples = connection.select_value(
        "SELECT reltuples FROM pg_class WHERE oid = '#{created_partition_identifier}'::regclass"
      )
      expect(reltuples).to be >= 0 # -1 means never analyzed
    end

    context 'when there are no created partitions' do
      let(:created_partitions) { [] }

      it 'analyzes nothing' do
        expect(executed_queries).not_to include(/ANALYZE \(SKIP_LOCKED\)/)
      end
    end

    context 'when the model does not set analyze_interval' do
      let(:model) do
        Class.new(ApplicationRecord) do
          include PartitionedTable

          partitioned_by :partition_id,
            strategy: :ci_sliding_list,
            next_partition_if: proc { false },
            detach_partition_if: proc { false }
        end
      end

      it 'analyzes the created partition using the default analyze_interval' do
        expect(executed_queries).to include(created_partition_analyze)
      end

      context 'when the table has never been analyzed' do
        let(:last_analyzed_at) { nil }

        it 'skips the whole-table ANALYZE but still analyzes the created partition', :aggregate_failures do
          queries = executed_queries

          expect(queries).not_to include(table_analyze)
          expect(queries).to include(created_partition_analyze)
        end

        context 'when syncing from the partition management worker' do
          let(:analyze_tables_with_default_interval) { true }

          it 'runs the whole-table ANALYZE instead', :aggregate_failures do
            queries = executed_queries

            expect(queries).to include(table_analyze)
            expect(queries).not_to include(created_partition_analyze)
          end
        end
      end
    end

    context 'when the whole-table ANALYZE is due in the same run' do
      let(:last_analyzed_at) { nil }

      it 'relies on the whole-table ANALYZE instead of analyzing the partition twice', :aggregate_failures do
        queries = executed_queries

        expect(queries).to include(table_analyze)
        expect(queries).not_to include(created_partition_analyze)
      end
    end

    context 'when the analyze_partitioned_tables_on_rotation flag is disabled' do
      before do
        stub_feature_flags(analyze_partitioned_tables_on_rotation: false)
      end

      it 'does not analyze the created partition' do
        expect(executed_queries).not_to include(created_partition_analyze)
      end
    end

    context 'when the ANALYZE on the created partition fails' do
      before do
        allow(connection).to receive(:execute).and_call_original
        allow(connection).to receive(:execute).with(created_partition_analyze)
          .and_raise(ActiveRecord::StatementInvalid, 'analyze failed')
      end

      it 'logs the failure without raising' do
        expect(Gitlab::AppLogger).to receive(:error).with(
          hash_including('message' => 'Failed to run ANALYZE on created partitions')
        )

        expect { run_analyze }.not_to raise_error
      end

      context 'when the whole-table ANALYZE is due' do
        let(:last_analyzed_at) { nil }

        it 'still analyzes the partitioned table' do
          expect(connection).to receive(:execute).with(table_analyze).and_call_original

          run_analyze
        end
      end
    end

    context 'when the whole-table ANALYZE is due but fails' do
      let(:last_analyzed_at) { nil }

      before do
        allow(connection).to receive(:execute).and_call_original
        allow(connection).to receive(:execute).with(table_analyze)
          .and_raise(ActiveRecord::StatementInvalid, 'analyze failed')
      end

      it 'still analyzes the created partition' do
        expect(Gitlab::AppLogger).to receive(:error).with(
          hash_including('message' => 'Failed to run ANALYZE on partitioned table')
        )
        expect(connection).to receive(:execute).with(created_partition_analyze).and_call_original

        run_analyze
      end
    end

    context 'when SKIP_LOCKED makes the ANALYZE a no-op' do
      before do
        allow(connection).to receive(:execute).and_call_original
        allow(connection).to receive(:execute).with(created_partition_analyze).and_return(nil)
      end

      it 'logs a warning for the statless partition' do
        expect(Gitlab::AppLogger).to receive(:warn).with(
          hash_including(
            'message' => 'ANALYZE skipped on created partition', 'partition_name' => created_partition_name
          )
        )

        run_analyze
      end
    end
  end

  describe 'strategies that support analyze_interval' do
    [
      ::Gitlab::Database::Partitioning::Time::MonthlyStrategy,
      ::Gitlab::Database::Partitioning::SlidingListStrategy,
      ::Gitlab::Database::Partitioning::CiSlidingListStrategy
    ].each do |klass|
      specify "#{klass} supports analyze_interval" do
        expect(klass).to be_method_defined(:analyze_interval)
      end
    end
  end
end
