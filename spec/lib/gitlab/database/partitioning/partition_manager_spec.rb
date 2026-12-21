# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::Database::Partitioning::PartitionManager, feature_category: :database do
  include ActiveSupport::Testing::TimeHelpers
  include Database::PartitioningHelpers
  include ExclusiveLeaseHelpers

  let(:partitioned_table_name) { :_test_gitlab_main_my_model_example_table }

  # What the Creator does is covered in partition_manager/creator_spec.rb
  context 'creating partitions (mocked)' do
    subject(:sync_partitions) { manager.sync_partitions }

    let(:manager) { described_class.new(model) }
    let(:model) { double(partitioning_strategy: partitioning_strategy, table_name: table, connection: connection) }
    let(:connection) { ActiveRecord::Base.connection }
    let(:table) { partitioned_table_name }
    let(:partitioning_strategy) do
      double(missing_partitions: partitions, extra_partitions: [], after_adding_partitions: nil, analyze_interval: nil,
        default_analyze_interval?: false)
    end

    let(:partitions) do
      [
        instance_double(Gitlab::Database::Partitioning::TimePartition,
          table: 'bar',
          partition_name: 'foo',
          to_create_sql: "CREATE TABLE _partition_1",
          to_attach_sql: "ALTER TABLE foo ATTACH PARTITION _partition_1"),
        instance_double(Gitlab::Database::Partitioning::TimePartition,
          table: 'bar',
          partition_name: 'foo2',
          to_create_sql: "CREATE TABLE _partition_2",
          to_attach_sql: "ALTER TABLE foo2 ATTACH PARTITION _partition_2")
      ]
    end

    context 'when the given table is partitioned' do
      before do
        create_partitioned_table(connection, table)

        allow(connection).to receive(:table_exists?).and_call_original
        allow(connection).to receive(:table_exists?).with(table).and_return(true)
        allow(connection).to receive(:execute).and_call_original
        expect(partitioning_strategy).to receive(:validate_and_fix)

        stub_exclusive_lease(described_class::MANAGEMENT_LEASE_KEY % table, timeout: described_class::LEASE_TIMEOUT)
      end

      it 'hands the missing partitions to the Creator', :aggregate_failures do
        expect(connection).not_to receive(:execute).with("LOCK TABLE \"#{table}\" IN ACCESS EXCLUSIVE MODE")
        expect_next_instance_of(described_class::Creator) do |creator|
          expect(creator).to receive(:create_partitions).with(partitions)
        end

        sync_partitions
      end

      describe '#create_and_detach_partitions' do
        it 'returns the created partitions' do
          allow_next_instance_of(described_class::Creator) do |creator|
            allow(creator).to receive(:create_partitions)
          end

          expect(manager.create_and_detach_partitions).to eq(partitions)
        end
      end

      context 'with explicitly provided connection' do
        let(:connection) { Ci::ApplicationRecord.connection }
        let(:manager) { described_class.new(model, connection: connection) }

        it 'uses the explicitly provided connection when any', :aggregate_failures do
          skip_if_multiple_databases_not_setup(:ci)

          expect(described_class::Creator).to receive(:new)
            .with(having_attributes(model: model, connection: connection), anything).and_wrap_original do |original, *args, **kwargs|
              original.call(*args, **kwargs).tap { |creator| expect(creator).to receive(:create_partitions).with(partitions) }
            end

          sync_partitions
        end
      end

      context 'when an ArgumentError occurs during partition management' do
        it 'raises error' do
          expect(partitioning_strategy).to receive(:missing_partitions).and_raise(ArgumentError)

          expect { sync_partitions }.to raise_error(ArgumentError)
        end

        it 'returns no created partitions from #create_and_detach_partitions when the error is not raised' do
          expect(partitioning_strategy).to receive(:missing_partitions).and_raise(ArgumentError)
          allow(Gitlab::ErrorTracking).to receive(:track_and_raise_for_dev_exception)

          expect(manager.create_and_detach_partitions).to be_nil
        end
      end

      context 'when an error occurs during partition management' do
        it 'does not raise an error' do
          expect(partitioning_strategy).to receive(:missing_partitions).and_raise('this should never happen (tm)')

          expect { sync_partitions }.not_to raise_error
        end

        it 'returns no created partitions from #create_and_detach_partitions' do
          expect(partitioning_strategy).to receive(:missing_partitions).and_raise('this should never happen (tm)')

          expect(manager.create_and_detach_partitions).to be_nil
        end
      end

      context 'when the failure comes after the run has decided what to change' do
        let(:partitioning_strategy) do
          double(
            missing_partitions: partitions,
            extra_partitions: [
              instance_double(Gitlab::Database::Partitioning::TimePartition, partition_name: 'foo0')
            ],
            after_adding_partitions: nil,
            analyze_interval: nil,
            default_analyze_interval?: false
          )
        end

        it 'names the partitions it had planned to create and detach' do
          allow(connection).to receive(:execute).with('CREATE TABLE _partition_1')
            .and_raise(ActiveRecord::StatementInvalid, 'statement timeout')

          expect(Gitlab::AppLogger).to receive(:error).with(
            hash_including(
              'class_name' => described_class.name,
              'message' => 'Failed to create / detach partition(s)',
              'partitions_to_create' => %w[foo foo2],
              'partitions_to_detach' => %w[foo0]
            )
          )

          sync_partitions
        end
      end
    end

    context 'when the database is not reachable' do
      # sync_partitions_ignore_db_error only rescues PG::Error, so anything else raised from here
      # escapes it and aborts a boot that runs before the database exists
      it 'logs empty partition lists rather than raising' do
        stub_exclusive_lease(described_class::MANAGEMENT_LEASE_KEY % table, timeout: described_class::LEASE_TIMEOUT)
        allow(partitioning_strategy).to receive(:validate_and_fix).and_raise(PG::ConnectionBad, 'database does not exist')

        expect(Gitlab::AppLogger).to receive(:error).with(
          hash_including(
            'message' => 'Failed to create / detach partition(s)',
            'partitions_to_create' => [],
            'partitions_to_detach' => []
          )
        )

        expect { sync_partitions }.not_to raise_error
      end
    end

    context 'when another process holds the lease of the table' do
      before do
        create_partitioned_table(connection, table)

        allow(connection).to receive(:table_exists?).and_call_original
        allow(connection).to receive(:table_exists?).with(table).and_return(true)

        stub_exclusive_lease_taken(
          described_class::MANAGEMENT_LEASE_KEY % table, timeout: described_class::LEASE_TIMEOUT)
      end

      it 'creates nothing and returns no created partitions', :aggregate_failures do
        created_partitions = nil

        control = ActiveRecord::QueryRecorder.new { created_partitions = manager.create_and_detach_partitions }

        expect(created_partitions).to be_nil
        expect(control.occurrences).not_to include(/CREATE TABLE _partition/)
      end
    end
  end

  context 'when the database is a logical replication subscriber (mocked)' do
    subject(:sync_partitions) { manager.sync_partitions }

    let(:manager) { described_class.new(model) }
    let(:model) { double(partitioning_strategy: partitioning_strategy, table_name: table, connection: connection) }
    let(:connection) { ActiveRecord::Base.connection }
    let(:table) { partitioned_table_name }
    let(:partitioning_strategy) do
      double(missing_partitions: [], missing_partitions_for_replica: partitions, extra_partitions: [],
        after_adding_partitions: nil, validate_and_fix: nil, analyze_interval: nil,
        default_analyze_interval?: false)
    end

    let(:partitions) do
      [
        instance_double(Gitlab::Database::Partitioning::TimePartition,
          table: 'bar',
          partition_name: 'foo',
          to_create_sql: "CREATE TABLE _partition_1",
          to_attach_sql: "ALTER TABLE foo ATTACH PARTITION _partition_1")
      ]
    end

    before do
      create_partitioned_table(connection, table)

      allow(connection).to receive(:table_exists?).and_call_original
      allow(connection).to receive(:table_exists?).with(table).and_return(true)
      allow(manager).to receive(:logical_replication_subscriber?).and_return(true)

      stub_exclusive_lease(described_class::MANAGEMENT_LEASE_KEY % table, timeout: described_class::LEASE_TIMEOUT)
    end

    it 'tells the Creator it runs on a replica and leaves the parent table and its existing partitions alone', :aggregate_failures do
      expect(described_class::Creator).to receive(:new)
        .with(an_instance_of(described_class::Context), logical_replication_subscriber: true)
        .and_wrap_original do |original, *args, **kwargs|
          original.call(*args, **kwargs).tap { |creator| expect(creator).to receive(:create_partitions).with(partitions) }
        end

      sync_partitions

      expect(partitioning_strategy).not_to have_received(:validate_and_fix)
      expect(partitioning_strategy).not_to have_received(:extra_partitions)
    end

    it 'logs that it runs in replica mode' do
      allow_next_instance_of(described_class::Creator) do |creator|
        allow(creator).to receive(:create_partitions)
      end
      allow(Gitlab::AppLogger).to receive(:info)

      sync_partitions

      expect(Gitlab::AppLogger).to have_received(:info).with(
        hash_including('message' => 'Checking state of dynamic postgres partitions', 'replica_mode' => true)
      )
    end
  end

  # What the Detacher does is covered in partition_manager/detacher_spec.rb
  context 'detaching partitions' do
    subject(:sync_partitions) { manager.sync_partitions }

    let(:manager) { described_class.new(model) }
    let(:model) { double(partitioning_strategy: partitioning_strategy, table_name: table, connection: connection) }
    let(:connection) { ActiveRecord::Base.connection }
    let(:table) { :_test_foo }
    let(:partitioning_strategy) do
      double(extra_partitions: extra_partitions, missing_partitions: [], after_adding_partitions: nil,
        analyze_interval: nil, default_analyze_interval?: false, detach_concurrently?: false, detachable_since: nil)
    end

    let(:extra_partitions) do
      [
        instance_double(Gitlab::Database::Partitioning::TimePartition, table: table, partition_name: 'foo1', to_detach_sql: 'SELECT 1'),
        instance_double(Gitlab::Database::Partitioning::TimePartition, table: table, partition_name: 'foo2', to_detach_sql: 'SELECT 2')
      ]
    end

    before do
      create_parent_table

      allow(connection).to receive(:table_exists?).and_call_original
      allow(connection).to receive(:table_exists?).with(table).and_return(true)
      expect(partitioning_strategy).to receive(:validate_and_fix)

      stub_exclusive_lease(described_class::MANAGEMENT_LEASE_KEY % table, timeout: described_class::LEASE_TIMEOUT)
    end

    def create_parent_table
      create_partitioned_table(connection, table)
    end

    it 'hands the extra partitions to the Detacher' do
      expect_next_instance_of(described_class::Detacher) do |detacher|
        expect(detacher).to receive(:detach).with(extra_partitions)
      end

      sync_partitions
    end

    it 'logs a failed detach instead of raising' do
      allow_next_instance_of(described_class::Detacher) do |detacher|
        allow(detacher).to receive(:detach).and_raise(ActiveRecord::StatementInvalid, 'boom')
      end

      expect(Gitlab::AppLogger).to receive(:error).with(
        hash_including(
          'message' => 'Failed to create / detach partition(s)',
          'partitions_to_detach' => %w[foo1 foo2]
        )
      )

      expect { sync_partitions }.not_to raise_error
    end

    it 'logs what the Detacher reports with the manager payload' do
      blocker = Gitlab::Database::Partitioning::DetachEligibility::Blocker.new(
        reason: :referencing_table_cannot_prune, level: :warn,
        details: { referencing_table: 'public._test_bar', foreign_key_name: 'fk_test_referencing' }
      )
      allow_next_instances_of(Gitlab::Database::Partitioning::DetachEligibility, extra_partitions.size) do |check|
        allow(check).to receive_messages(detachable?: false, blocker: blocker)
      end
      allow(Gitlab::AppLogger).to receive(:warn)

      extra_partitions.each do |partition|
        expect(Gitlab::AppLogger).to receive(:warn).with({
          'class_name' => described_class.name,
          'message' => 'Deferred detaching partition',
          'blocker_reason' => :referencing_table_cannot_prune,
          'partition_name' => partition.partition_name,
          'table_name' => table,
          'connection_name' => 'main',
          'referencing_table' => 'public._test_bar',
          'foreign_key_name' => 'fk_test_referencing'
        })
      end

      sync_partitions
    end
  end

  describe '#detach_partitions' do
    around do |ex|
      travel_to(Date.parse('2021-06-23')) do
        ex.run
      end
    end

    subject { described_class.new(my_model).sync_partitions }

    let(:connection) { ActiveRecord::Base.connection }
    let(:my_model) do
      Class.new(ApplicationRecord) do
        include PartitionedTable

        partitioned_by :created_at, strategy: :monthly, retain_for: 1.month
      end
    end

    before do
      connection.execute(<<~SQL)
        CREATE TABLE #{partitioned_table_name}
        (id serial not null, created_at timestamptz not null, primary key (id, created_at))
        PARTITION BY RANGE (created_at);

        CREATE TABLE #{Gitlab::Database::DYNAMIC_PARTITIONS_SCHEMA}.#{partitioned_table_name}_202104
        PARTITION OF #{partitioned_table_name}
        FOR VALUES FROM ('2021-04-01') TO ('2021-05-01');

        CREATE TABLE #{Gitlab::Database::DYNAMIC_PARTITIONS_SCHEMA}.#{partitioned_table_name}_202105
        PARTITION OF #{partitioned_table_name}
        FOR VALUES FROM ('2021-05-01') TO ('2021-06-01');
      SQL

      my_model.table_name = partitioned_table_name

      # Also create all future partitions so that the sync is only trying to detach old partitions
      my_model.partitioning_strategy.missing_partitions.each do |p|
        connection.execute p.to_create_sql
        connection.execute p.to_attach_sql
      end
    end

    def num_tables
      connection.select_value(<<~SQL)
        SELECT COUNT(*)
        FROM pg_class
        where relkind IN ('r', 'p')
      SQL
    end

    it 'detaches exactly one partition' do
      expect { subject }.to change { find_partitions(my_model.table_name).size }.from(9).to(8)
    end

    it 'detaches the old partition' do
      expect { subject }.to change { has_partition(my_model, 2.months.ago.beginning_of_month) }.from(true).to(false)
    end

    it 'deletes zero tables' do
      expect { subject }.not_to change { num_tables }
    end

    context 'when the database is a logical replication subscriber' do
      before do
        allow_next_instance_of(described_class) do |manager|
          allow(manager).to receive(:logical_replication_subscriber?).and_return(true)
        end
      end

      it 'detaches nothing and schedules no drop', :aggregate_failures do
        expect(Gitlab::AppLogger).not_to receive(:error)

        expect { subject }.not_to change { find_partitions(my_model.table_name).size }

        expect(Postgresql::DetachedPartition.count).to eq(0)
      end
    end

    context 'when retain_for is raised before the detached partitions are dropped' do
      let(:dynamic_schema) { Gitlab::Database::DYNAMIC_PARTITIONS_SCHEMA }
      let(:catch_all) { "#{partitioned_table_name}_000000" }
      let(:dropper) { Gitlab::Database::Partitioning::DetachedPartitionDropper.new }
      let(:raised_model) do
        Class.new(ApplicationRecord) do
          include PartitionedTable

          partitioned_by :created_at, strategy: :monthly, retain_for: :ever
        end
      end

      before do
        connection.execute(<<~SQL)
          CREATE TABLE #{dynamic_schema}.#{catch_all}
          PARTITION OF #{partitioned_table_name}
          FOR VALUES FROM (MINVALUE) TO ('2021-04-01');

          INSERT INTO #{partitioned_table_name} (created_at) VALUES ('2021-03-15'), ('2021-04-15');
        SQL

        raised_model.table_name = partitioned_table_name
        allow(dropper).to receive(:sleep)

        subject
      end

      def raised_sync
        described_class.new(raised_model).sync_partitions
      end

      def old_rows
        connection.select_value("SELECT COUNT(*) FROM #{partitioned_table_name} WHERE created_at < '2021-05-01'")
      end

      def catch_all_bounds
        find_partition_definition(catch_all, schema: dynamic_schema)&.fetch('condition')
      end

      it 'leaves the catch-all to the dropper and creates the other missing partitions', :aggregate_failures do
        connection.execute("DROP TABLE #{dynamic_schema}.#{partitioned_table_name}_202112")
        allow(Gitlab::AppLogger).to receive(:warn).and_call_original

        raised_sync

        expect(find_partition_definition(catch_all, schema: dynamic_schema)).to be_nil
        expect(old_rows).to eq(0)
        expect(find_partition_definition("#{partitioned_table_name}_202112", schema: dynamic_schema)).to be_present
        expect(Gitlab::AppLogger).to have_received(:warn).with(hash_including(
          'message' => 'Deferred creating partition until its detached table is dropped',
          'partition_name' => catch_all
        ))
      end

      it 'creates the catch-all empty once the dropper has dropped the detached tables', :aggregate_failures do
        allow(Gitlab::AppLogger).to receive(:error).and_call_original

        raised_sync
        travel 8.days
        dropper.perform
        raised_sync

        expect(catch_all_bounds).to start_with("FOR VALUES FROM (MINVALUE) TO ('2021-05-01")
        expect(old_rows).to eq(0)
        expect(Postgresql::DetachedPartition.count).to eq(0)
        expect(connection.table_exists?("#{dynamic_schema}.#{partitioned_table_name}_202104")).to be(false)
        expect(Gitlab::AppLogger).not_to have_received(:error)
          .with(hash_including('message' => 'Prevented an attempt to drop an attached database partition'))
      end

      it 'keeps every row when the detached tables are re-attached by hand before the drop', :aggregate_failures do
        raised_sync

        connection.execute(<<~SQL)
          ALTER TABLE #{partitioned_table_name}
          ATTACH PARTITION #{dynamic_schema}.#{partitioned_table_name}_202104
          FOR VALUES FROM ('2021-04-01') TO ('2021-05-01');

          ALTER TABLE #{partitioned_table_name}
          ATTACH PARTITION #{dynamic_schema}.#{catch_all}
          FOR VALUES FROM (MINVALUE) TO ('2021-04-01');
        SQL

        raised_sync
        travel 8.days
        dropper.perform

        expect(old_rows).to eq(2)
        expect(Postgresql::DetachedPartition.count).to eq(0)
      end

      it 'creates the catch-all empty when its detached table is already gone', :aggregate_failures do
        connection.execute("DROP TABLE #{dynamic_schema}.#{catch_all}")

        raised_sync

        expect(catch_all_bounds).to start_with("FOR VALUES FROM (MINVALUE) TO ('2021-05-01")
        expect(old_rows).to eq(0)
      end
    end
  end

  # What the Analyzer does is covered in partition_manager/analyzer_spec.rb
  describe 'analyzing after the sync' do
    let(:connection) { my_model.connection }
    let(:manager) { described_class.new(my_model, connection: connection) }
    let(:analyze_regex) { /ANALYZE \(SKIP_LOCKED\) "#{partitioned_table_name}"/ }
    let(:my_model) do
      Class.new(ApplicationRecord) do
        include PartitionedTable

        partitioned_by :partition_id,
          strategy: :ci_sliding_list,
          next_partition_if: proc { false },
          detach_partition_if: proc { false },
          analyze_interval: 1.week
      end
    end

    before do
      my_model.table_name = partitioned_table_name

      connection.execute("CREATE TABLE #{partitioned_table_name} (id serial) PARTITION BY LIST (id)")
    end

    it 'analyzes the table once the sync has created its first partition' do
      control = ActiveRecord::QueryRecorder.new { manager.sync_partitions }

      expect(control.occurrences).to include(analyze_regex)
    end

    it 'passes the created partitions and the worker flag to the Analyzer' do
      expect_next_instance_of(described_class::Analyzer) do |analyzer|
        expect(analyzer).to receive(:run).with(
          contain_exactly(have_attributes(partition_name: start_with(partitioned_table_name.to_s))),
          analyze_tables_with_default_interval: true
        )
      end

      manager.sync_partitions(analyze_tables_with_default_interval: true)
    end

    context 'when analyze is false' do
      it 'does not analyze' do
        expect(described_class::Analyzer).not_to receive(:new)

        manager.sync_partitions(analyze: false)
      end
    end

    context 'when the ANALYZE fails' do
      before do
        allow(connection).to receive(:execute).and_call_original
        allow(connection).to receive(:execute).with(analyze_regex)
          .and_raise(ActiveRecord::StatementInvalid, 'analyze failed')
      end

      it 'keeps the created partitions and does not report a create / detach failure', :aggregate_failures do
        expect(Gitlab::AppLogger).to receive(:error).with(
          hash_including('message' => 'Failed to run ANALYZE on partitioned table')
        )
        expect(Gitlab::AppLogger).not_to receive(:error).with(
          hash_including('message' => 'Failed to create / detach partition(s)')
        )

        expect { manager.sync_partitions }.to change {
          Gitlab::Database::PostgresPartition.for_parent_table(partitioned_table_name).count
        }.from(0)
      end
    end

    describe 'running the analyze apart from the partition changes' do
      it 'analyzes in #analyze_partitions, after #create_and_detach_partitions', :aggregate_failures do
        created_partitions = nil

        control = ActiveRecord::QueryRecorder.new { created_partitions = manager.create_and_detach_partitions }
        expect(control.occurrences).not_to include(analyze_regex)

        control = ActiveRecord::QueryRecorder.new { manager.analyze_partitions(created_partitions) }
        expect(control.occurrences).to include(analyze_regex)
      end

      context 'when another process holds the lease of the table' do
        before do
          stub_exclusive_lease_taken(
            described_class::MANAGEMENT_LEASE_KEY % partitioned_table_name, timeout: described_class::LEASE_TIMEOUT)
        end

        it 'does not analyze in #analyze_partitions' do
          control = ActiveRecord::QueryRecorder.new { manager.analyze_partitions([]) }

          expect(control.occurrences).not_to include(analyze_regex)
        end

        it 'does not analyze in #sync_partitions' do
          control = ActiveRecord::QueryRecorder.new { manager.sync_partitions(analyze: true) }

          expect(control.occurrences).not_to include(analyze_regex)
        end
      end
    end
  end

  context 'creating and then detaching partitions for a table' do
    let(:connection) { ActiveRecord::Base.connection }
    let(:my_model) do
      Class.new(ApplicationRecord) do
        include PartitionedTable

        partitioned_by :created_at, strategy: :monthly, retain_for: 1.month
      end
    end

    before do
      my_model.table_name = partitioned_table_name

      connection.execute(<<~SQL)
        CREATE TABLE #{partitioned_table_name}
        (id serial not null, created_at timestamptz not null, primary key (id, created_at))
        PARTITION BY RANGE (created_at);
      SQL
    end

    def num_partitions(model)
      find_partitions(model.table_name, schema: Gitlab::Database::DYNAMIC_PARTITIONS_SCHEMA).size
    end

    it 'creates partitions for the future then drops the oldest one after a month' do
      # 1 month for the current month, 1 month for the old month that we're retaining data for, headroom
      expected_num_partitions = (Gitlab::Database::Partitioning::Time::MonthlyStrategy::HEADROOM + 2.months) / 1.month
      expect { described_class.new(my_model).sync_partitions }.to change { num_partitions(my_model) }.from(0).to(expected_num_partitions)

      travel 1.month

      expect { described_class.new(my_model).sync_partitions }.to change { has_partition(my_model, 2.months.ago.beginning_of_month) }.from(true).to(false).and(change { num_partitions(my_model) }.by(0))
    end
  end

  def has_partition(model, month)
    Gitlab::Database::PostgresPartition.for_parent_table(model.table_name).any? do |partition|
      Gitlab::Database::Partitioning::TimePartition.from_sql(
        model.table_name,
        partition.name,
        partition.condition
      ).from == month
    end
  end

  def create_partitioned_table(connection, table)
    connection.execute(<<~SQL)
      CREATE TABLE #{table}
      (id serial not null, created_at timestamptz not null, primary key (id, created_at))
      PARTITION BY RANGE (created_at);
    SQL
  end
end
