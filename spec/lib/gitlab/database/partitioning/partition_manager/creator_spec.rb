# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::Database::Partitioning::PartitionManager::Creator, feature_category: :database do
  include Database::PartitioningHelpers
  include Database::TriggerHelpers
  include Gitlab::Database::MigrationHelpers::LooseForeignKeyHelpers
  using RSpec::Parameterized::TableSyntax

  let(:partitioned_table_name) { :_test_gitlab_main_my_model_example_table }
  let(:logical_replication_subscriber) { false }
  let(:partition_manager_class) { Gitlab::Database::Partitioning::PartitionManager }
  let(:creator) do
    manager_context = partition_manager_class::Context.new(model, connection: connection)

    described_class.new(manager_context, logical_replication_subscriber: logical_replication_subscriber)
  end

  describe '#missing_partitions' do
    let(:connection) { ActiveRecord::Base.connection }
    let(:table) { partitioned_table_name }
    let(:model) { double(partitioning_strategy: partitioning_strategy, table_name: table, connection: connection) }
    let(:partition) { instance_double(Gitlab::Database::Partitioning::TimePartition, partition_name: "#{table}_1") }
    let(:replica_partition) do
      instance_double(Gitlab::Database::Partitioning::TimePartition, partition_name: "#{table}_2")
    end

    let(:partitioning_strategy) do
      double(missing_partitions: [partition], missing_partitions_for_replica: [replica_partition])
    end

    it 'returns nothing when the table does not exist' do
      expect(creator.missing_partitions).to eq([])
    end

    context 'when the table exists' do
      before do
        create_partitioned_table(connection, table)
      end

      it 'returns the partitions the strategy is missing' do
        expect(creator.missing_partitions).to eq([partition])
      end

      context 'when the database is a logical replication subscriber' do
        let(:logical_replication_subscriber) { true }

        it 'returns the partitions the strategy needs on a replica' do
          expect(creator.missing_partitions).to eq([replica_partition])
        end
      end

      context 'when the partition was detached and its table is awaiting its drop' do
        let(:drop_after) { 1.day.from_now }

        before do
          Postgresql::DetachedPartition.create!(table_name: partition.partition_name, drop_after: drop_after)
        end

        it 'creates it again once the detached table is gone' do
          expect(creator.missing_partitions).to eq([partition])
        end

        context 'when the detached table still exists' do
          before do
            connection.execute(<<~SQL)
              CREATE TABLE #{Gitlab::Database::DYNAMIC_PARTITIONS_SCHEMA}.#{partition.partition_name} (id serial)
            SQL
          end

          it 'defers creating it and logs why', :aggregate_failures do
            expect(Gitlab::AppLogger).to receive(:warn).with(hash_including(
              'message' => 'Deferred creating partition until its detached table is dropped',
              'partition_name' => partition.partition_name
            ))

            expect(creator.missing_partitions).to eq([])
          end
        end
      end
    end
  end

  describe '#create_partitions' do
    subject(:create_partitions) { creator.create_partitions(partitions) }

    let(:connection) { ActiveRecord::Base.connection }
    let(:table) { partitioned_table_name }
    let(:model) { double(partitioning_strategy: partitioning_strategy, table_name: table, connection: connection) }
    let(:partitioning_strategy) { double(after_adding_partitions: nil) }
    let(:partitions) do
      [
        instance_double(Gitlab::Database::Partitioning::TimePartition,
          table: table, partition_name: 'foo',
          to_create_sql: 'CREATE TABLE _partition_1', to_attach_sql: 'ALTER TABLE foo ATTACH PARTITION _partition_1'),
        instance_double(Gitlab::Database::Partitioning::TimePartition,
          table: table, partition_name: 'foo2',
          to_create_sql: 'CREATE TABLE _partition_2', to_attach_sql: 'ALTER TABLE foo2 ATTACH PARTITION _partition_2')
      ]
    end

    before do
      create_partitioned_table(connection, table)

      allow(connection).to receive(:execute).and_call_original
      allow(connection).to receive(:execute).with(/\A(CREATE TABLE _partition|ALTER TABLE foo)/)
    end

    it 'creates every partition table before attaching any, which locks the parent' do
      expect(connection).to receive(:execute).with('CREATE TABLE _partition_1').ordered
      expect(connection).to receive(:execute).with('CREATE TABLE _partition_2').ordered
      expect(connection).to receive(:execute).with('ALTER TABLE foo ATTACH PARTITION _partition_1').ordered
      expect(connection).to receive(:execute).with('ALTER TABLE foo2 ATTACH PARTITION _partition_2').ordered

      create_partitions
    end

    it 'logs each created partition' do
      allow(Gitlab::AppLogger).to receive(:info)

      create_partitions

      partitions.each do |partition|
        expect(Gitlab::AppLogger).to have_received(:info)
          .with(hash_including('message' => 'Created partition', 'partition_name' => partition.partition_name))
      end
    end

    it 'lets the strategy act on the added partitions' do
      create_partitions

      expect(partitioning_strategy).to have_received(:after_adding_partitions)
    end

    context 'when the database is a logical replication subscriber' do
      let(:logical_replication_subscriber) { true }

      it 'leaves the parent table alone' do
        create_partitions

        expect(partitioning_strategy).not_to have_received(:after_adding_partitions)
      end
    end
  end

  describe 'creating the missing partitions' do
    subject(:create_partitions) { creator.create_partitions(creator.missing_partitions) }

    let(:connection) { ActiveRecord::Base.connection }
    let(:model) { my_model }
    let(:my_model) do
      Class.new(ApplicationRecord) do
        include PartitionedTable

        partitioned_by :created_at, strategy: :monthly, retain_for: :ever
      end
    end

    context 'when single database is configured' do
      before do
        skip_if_database_exists(:ci)

        my_model.table_name = partitioned_table_name

        create_partitioned_table(connection, partitioned_table_name)
      end

      it 'creates partitions' do
        expect { create_partitions }.to change {
          find_partitions(my_model.table_name, schema: Gitlab::Database::DYNAMIC_PARTITIONS_SCHEMA).size
        }.from(0)
      end
    end

    context 'when partitioned table has a loose foreign key trigger' do
      before do
        my_model.table_name = partitioned_table_name
        create_partitioned_table(connection, partitioned_table_name)

        track_record_deletions(my_model.table_name)
      end

      it 'attaches LFK trigger on the newly created partitions' do
        expect(trigger_exists?(my_model.table_name, record_deletion_trigger_name(my_model.table_name))).to be(true)

        expect { create_partitions }.to change {
          find_partitions(my_model.table_name, schema: Gitlab::Database::DYNAMIC_PARTITIONS_SCHEMA).size
        }.from(0)

        partitions = find_partitions(my_model.table_name, schema: Gitlab::Database::DYNAMIC_PARTITIONS_SCHEMA)
        partitions.each do |partition|
          partition_name = partition.first
          expect(trigger_exists?(partition_name, record_deletion_trigger_name(partition_name),
            Gitlab::Database::DYNAMIC_PARTITIONS_SCHEMA)).to be(true)
        end
      end
    end

    context 'when the partitioned table routes deleted records by sharding keys' do
      # Three targets, one with source different from the target column, mirroring the richest
      # real case (clusters: group_id routes to namespace_id).
      let(:sharding_key_targets) do
        [
          { table: 'loose_foreign_keys_project_deleted_records', column: 'project_id', source: 'project_id' },
          { table: 'loose_foreign_keys_namespace_deleted_records', column: 'namespace_id', source: 'group_id' },
          { table: 'loose_foreign_keys_organization_deleted_records', column: 'organization_id',
            source: 'organization_id' }
        ]
      end

      let(:targets_json) { sharding_key_targets.to_json }

      before do
        my_model.table_name = partitioned_table_name
        create_partitioned_table(connection, partitioned_table_name)

        connection.execute(<<~SQL)
          ALTER TABLE #{partitioned_table_name}
            ADD COLUMN project_id bigint,
            ADD COLUMN group_id bigint,
            ADD COLUMN organization_id bigint;

          CREATE TRIGGER #{record_deletion_trigger_name(partitioned_table_name)}
          AFTER DELETE ON #{partitioned_table_name} REFERENCING OLD TABLE AS old_table
          FOR EACH STATEMENT
          EXECUTE FUNCTION insert_into_loose_foreign_keys_deleted_records_override_table('#{partitioned_table_name}', '#{targets_json}');
        SQL

        allow(creator).to receive(:sharding_keys_for).and_return(sharding_key_targets)
      end

      it 'attaches routed LFK triggers on the newly created partitions' do
        expect { create_partitions }.to change {
          find_partitions(my_model.table_name, schema: Gitlab::Database::DYNAMIC_PARTITIONS_SCHEMA).size
        }.from(0)

        partitions = find_partitions(my_model.table_name, schema: Gitlab::Database::DYNAMIC_PARTITIONS_SCHEMA)
        partitions.each do |partition|
          partition_name = partition.first
          action_statement = find_trigger_def(partition_name,
            record_deletion_trigger_name(partition_name))['action_statement']

          expect(action_statement).to include('insert_into_loose_foreign_keys_deleted_records_override_table')
          expect(action_statement).to include("'#{partitioned_table_name}'")
          expect(action_statement).to include(targets_json)
        end
      end
    end

    context 'when multiple databases are configured' do
      before do
        skip_if_shared_database(:ci)

        my_model.table_name = partitioned_table_name

        create_partitioned_table(connection, partitioned_table_name)

        stub_feature_flags(automatic_lock_writes_on_table: ff_enabled)
      end

      where(:gitlab_schema, :database, :expectation) do
        :gitlab_main | :main | false
        :gitlab_main | :ci   | true
        :gitlab_ci   | :main | true
        :gitlab_ci   | :ci   | false
      end
      with_them do
        let(:partitioned_table_name) { "_test_gitlab_#{database}_my_model_example_#{gitlab_schema}" }
        let(:base_model) { Gitlab::Database.schemas_to_base_models[gitlab_schema].first }
        let(:connection) { Gitlab::Database.database_base_models[database.to_s].connection }

        let(:my_model) do
          Class.new(base_model) do
            include PartitionedTable

            partitioned_by :created_at, strategy: :monthly, retain_for: :ever
          end
        end

        let(:partitions) do
          Gitlab::Database::PostgresPartition.using_connection(connection) { Gitlab::Database::PostgresPartition.for_parent_table(partitioned_table_name).to_a }
        end

        let(:partitions_locked_for_writes?) do
          partitions.map do |partition|
            Gitlab::Database::LockWritesManager.new(
              table_name: "#{partition.schema}.#{partition.name}",
              connection: connection,
              database_name: gitlab_schema
            ).table_locked_for_writes?
          end.all?(true)
        end

        context 'when feature flag is enabled' do
          let(:ff_enabled) { true }

          it "matches expectation" do
            create_partitions

            expect(partitions_locked_for_writes?).to eq(expectation)
          end
        end

        context 'when feature flag is disabled' do
          let(:ff_enabled) { false }

          it "does not lock created partition" do
            create_partitions

            expect(partitions_locked_for_writes?).to be(false)
          end
        end
      end
    end
  end

  def create_partitioned_table(connection, table)
    connection.execute(<<~SQL)
      CREATE TABLE #{table}
      (id serial not null, created_at timestamptz not null, primary key (id, created_at))
      PARTITION BY RANGE (created_at);
    SQL
  end

  def execute(sql)
    # Needed by track_record_deletions
    connection.execute(sql)
  end
end
