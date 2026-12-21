# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::Database::Partitioning::PartitionManager::Detacher, feature_category: :database do
  include ActiveSupport::Testing::TimeHelpers
  include Database::PartitioningHelpers
  using RSpec::Parameterized::TableSyntax

  let(:partition_manager_class) { Gitlab::Database::Partitioning::PartitionManager }
  let(:detacher) do
    manager_context = partition_manager_class::Context.new(model, connection: connection)

    described_class.new(manager_context)
  end

  describe '#extra_partitions' do
    let(:connection) { ActiveRecord::Base.connection }
    let(:table) { :_test_gitlab_main_detacher_table }
    let(:partition) { instance_double(Gitlab::Database::Partitioning::TimePartition) }
    let(:model) do
      double(partitioning_strategy: double(extra_partitions: [partition]), table_name: table, connection: connection)
    end

    it 'returns nothing when the table does not exist' do
      expect(detacher.extra_partitions).to eq([])
    end

    context 'when the table exists' do
      before do
        create_partitioned_table(connection, table)
      end

      it 'returns the partitions the strategy no longer retains' do
        expect(detacher.extra_partitions).to eq([partition])
      end
    end
  end

  describe '#detach' do
    subject(:detach) { detacher.detach(extra_partitions) }

    let(:model) { double(partitioning_strategy: partitioning_strategy, table_name: table, connection: connection) }
    let(:connection) { ActiveRecord::Base.connection }
    let(:table) { :_test_foo }
    let(:partitioning_strategy) do
      double(extra_partitions: extra_partitions, missing_partitions: [], after_adding_partitions: nil,
        analyze_interval: nil, default_analyze_interval?: false, detach_concurrently?: false, detachable_since: nil)
    end

    let(:extra_partitions) do
      [
        instance_double(Gitlab::Database::Partitioning::TimePartition, table: table, partition_name: 'foo1',
          to_detach_sql: 'SELECT 1'),
        instance_double(Gitlab::Database::Partitioning::TimePartition, table: table, partition_name: 'foo2',
          to_detach_sql: 'SELECT 2')
      ]
    end

    before do
      create_parent_table
    end

    def create_parent_table
      create_partitioned_table(connection, table)
    end

    it 'detaches each extra partition' do
      extra_partitions.each { |p| expect(detacher).to receive(:detach_one_partition).with(p) }

      detach
    end

    it 'tells the eligibility check that the detach will not be concurrent' do
      expect(Gitlab::Database::Partitioning::DetachEligibility).to receive(:new)
        .with(anything, connection: connection, detach_concurrently: false)
        .exactly(extra_partitions.size).times.and_call_original

      detach
    end

    context 'when the eligibility check hits a database error' do
      before do
        allow_next_instances_of(Gitlab::Database::Partitioning::DetachEligibility, extra_partitions.size) do |check|
          allow(check).to receive(:detachable?).and_raise(ActiveRecord::StatementInvalid, 'statement timeout')
        end
      end

      it 'does not detach the partitions' do
        expect { detach }.not_to change { Postgresql::DetachedPartition.count }
      end

      it 'logs the error against each partition' do
        allow(Gitlab::AppLogger).to receive(:error)

        extra_partitions.each do |partition|
          expect(Gitlab::AppLogger).to receive(:error).with(
            hash_including(
              'message' => 'Cannot detach partition',
              'blocker_reason' => :database_error,
              'exception_message' => /statement timeout/,
              'partition_name' => partition.partition_name
            )
          )
        end

        detach
      end
    end

    context 'when a partition is not detachable' do
      let(:blocker_level) { :warn }
      let(:blocker) do
        Gitlab::Database::Partitioning::DetachEligibility::Blocker.new(
          reason: :referencing_table_cannot_prune, level: blocker_level,
          details: { referencing_table: 'public._test_bar', foreign_key_name: 'fk_test_referencing' }
        )
      end

      before do
        allow_next_instances_of(Gitlab::Database::Partitioning::DetachEligibility, extra_partitions.size) do |check|
          allow(check).to receive_messages(detachable?: false, blocker: blocker)
        end
      end

      it 'defers every partition without opening a transaction' do
        expect(Gitlab::Database::Partitioning::WithPartitioningLockRetries).not_to receive(:new)

        expect { detach }.not_to change { Postgresql::DetachedPartition.count }
      end

      it 'logs each deferral with the details of its blocker' do
        allow(Gitlab::AppLogger).to receive(:warn)

        extra_partitions.each do |partition|
          expect(Gitlab::AppLogger).to receive(:warn).with({
            'class_name' => partition_manager_class.name,
            'message' => 'Deferred detaching partition',
            'blocker_reason' => :referencing_table_cannot_prune,
            'partition_name' => partition.partition_name,
            'table_name' => table,
            'connection_name' => 'main',
            'referencing_table' => 'public._test_bar',
            'foreign_key_name' => 'fk_test_referencing'
          })
        end

        detach
      end

      context 'when the blocker is at error level' do
        let(:blocker_level) { :error }

        it 'logs an error for each blocker' do
          expect(Gitlab::AppLogger).to receive(:error)
            .with(hash_including('message' => 'Cannot detach partition'))
            .exactly(extra_partitions.size).times

          detach
        end

        it 'does not raise' do
          expect { detach }.not_to raise_error
        end
      end

      context 'when the blocker asks for another log level' do
        where(:blocker_level, :log_method) do
          :info  | :info
          :error | :error
        end

        with_them do
          it 'logs the blockers at that level' do
            allow(Gitlab::AppLogger).to receive(log_method)

            extra_partitions.each do |partition|
              expect(Gitlab::AppLogger).to receive(log_method).with(
                hash_including(
                  'blocker_reason' => :referencing_table_cannot_prune,
                  'partition_name' => partition.partition_name
                )
              )
            end

            detach
          end
        end
      end

      context 'when the partition has been deferred for longer than the referencing side can take' do
        let(:max_detach_deferral) do
          described_class::RETAIN_DETACHED_PARTITIONS_FOR + described_class::DETACH_DEFERRAL_GRACE
        end

        let(:blocker) do
          Gitlab::Database::Partitioning::DetachEligibility::Blocker.new(
            reason: :counterpart_partition_present, level: :info,
            details: { referencing_table: 'public._test_bar', partition_id: 101 }
          )
        end

        before do
          allow(partitioning_strategy).to receive(:detachable_since).and_return(detachable_since)
        end

        context 'when the wait is still inside that window' do
          let(:detachable_since) { max_detach_deferral.ago + 1.hour }

          it 'reports the deferral at the level the blocker asked for' do
            allow(Gitlab::AppLogger).to receive(:info)
            expect(Gitlab::AppLogger).not_to receive(:warn)

            extra_partitions.each do |partition|
              expect(Gitlab::AppLogger).to receive(:info).with(
                hash_including(
                  'blocker_reason' => :counterpart_partition_present,
                  'partition_name' => partition.partition_name
                )
              )
            end

            detach
          end
        end

        context 'when the wait is past that window' do
          let(:detachable_since) { max_detach_deferral.ago - 1.hour }

          it 'reports the long wait separately from the deferral it logged' do
            allow(Gitlab::AppLogger).to receive(:info)
            allow(Gitlab::AppLogger).to receive(:warn)

            extra_partitions.each do |partition|
              expect(Gitlab::AppLogger).to receive(:info).with(
                hash_including(
                  'message' => 'Deferred detaching partition',
                  'blocker_reason' => :counterpart_partition_present,
                  'partition_name' => partition.partition_name
                )
              )

              expect(Gitlab::AppLogger).to receive(:warn).with(
                hash_including(
                  'message' => 'Detach deferred for too long',
                  'blocker_reason' => :counterpart_partition_present,
                  'deferral_duration_s' => be_within(1.minute).of(max_detach_deferral + 1.hour),
                  'partition_name' => partition.partition_name
                )
              )
            end

            detach
          end

          context 'when the blocker is at error level' do
            let(:blocker) do
              Gitlab::Database::Partitioning::DetachEligibility::Blocker.new(
                reason: :referencing_table_cannot_prune, level: :error, details: {}
              )
            end

            it 'does not report a long wait, because an error is not a deferral' do
              expect(Gitlab::AppLogger).not_to receive(:warn)
              expect(Gitlab::AppLogger).to receive(:error)
                .with(hash_including('message' => 'Cannot detach partition'))
                .exactly(extra_partitions.size).times

              detach
            end
          end
        end
      end
    end

    context 'when only one partition is blocked' do
      let(:blocked_partition) { extra_partitions.first }

      before do
        allow(Gitlab::Database::Partitioning::DetachEligibility).to receive(:new)
          .and_wrap_original do |method, partition, **kwargs|
            method.call(partition, **kwargs).tap do |check|
              next unless partition == blocked_partition

              allow(check).to receive(:detachable?).and_raise(ActiveRecord::StatementInvalid, 'statement timeout')
            end
          end
      end

      it 'detaches the partition that is eligible' do
        expect { detach }.to change { Postgresql::DetachedPartition.pluck(:table_name) }.to(%w[foo2])
      end

      it 'logs an error naming the blocked one' do
        expect(Gitlab::AppLogger).to receive(:error).with(
          hash_including(
            'message' => 'Cannot detach partition',
            'blocker_reason' => :database_error,
            'partition_name' => blocked_partition.partition_name
          )
        )

        detach
      end
    end

    context 'when the strategy detaches concurrently' do
      let(:partitioning_strategy) do
        double(extra_partitions: extra_partitions, missing_partitions: [], after_adding_partitions: nil,
          analyze_interval: nil, default_analyze_interval?: false, detach_concurrently?: true)
      end

      let(:extra_partitions) do
        %w[_test_foo1 _test_foo2].map do |partition_name|
          instance_double(Gitlab::Database::Partitioning::MultipleNumericListPartition,
            table: table, partition_name: partition_name, to_detach_sql: 'SELECT 1')
        end
      end

      it 'tells the eligibility check that the detach will be concurrent' do
        expect(Gitlab::Database::Partitioning::DetachEligibility).to receive(:new)
          .with(anything, connection: connection, detach_concurrently: true)
          .exactly(extra_partitions.size).times.and_call_original

        detach
      end

      it 'asks each partition for the concurrent form of DETACH' do
        first, second = extra_partitions

        expect(first).to receive(:to_detach_sql).with(concurrently: true).and_return('SELECT 1')
        expect(second).to receive(:to_detach_sql).with(concurrently: true).and_return('SELECT 2')

        detach
      end

      it 'detaches without lock retries, which cannot wrap a statement running outside a transaction' do
        expect(Gitlab::Database::Partitioning::WithPartitioningLockRetries).not_to receive(:new)

        expect { detach }.to change { Postgresql::DetachedPartition.count }.by(2)
      end

      it 'keeps the cleanup record of a partition whose detach fails' do
        allow(connection).to receive(:execute).and_call_original
        allow(connection).to receive(:execute).with('SELECT 1').and_raise(ActiveRecord::StatementInvalid, 'boom')

        expect { detach }.to raise_error(ActiveRecord::StatementInvalid, /boom/)
          .and change { Postgresql::DetachedPartition.pluck(:table_name) }.to(%w[_test_foo1])
      end

      context 'when an earlier detach attempt failed and left its cleanup records' do
        # Rows written by earlier attempts on the still-attached partition
        let!(:stale_records) do
          Array.new(2) { Postgresql::DetachedPartition.create!(table_name: '_test_foo1', drop_after: 1.day.from_now) }
        end

        it 'deletes them before creating the new record' do
          freeze_time do
            detach

            expect(Postgresql::DetachedPartition.where(table_name: '_test_foo1'))
              .to contain_exactly(have_attributes(
                drop_after: Time.current + described_class::RETAIN_DETACHED_PARTITIONS_FOR
              ))
          end
        end

        it 'deletes them even when the detach fails again' do
          allow(connection).to receive(:execute).and_call_original
          allow(connection).to receive(:execute).with('SELECT 1').and_raise(ActiveRecord::StatementInvalid, 'boom')

          expect { detach }.to raise_error(ActiveRecord::StatementInvalid, /boom/)

          records = Postgresql::DetachedPartition.where(table_name: '_test_foo1')
          expect(records.count).to eq(1)
          expect(records).not_to include(*stale_records)
        end
      end

      it 'records the concurrent form as a log field' do
        allow(Gitlab::AppLogger).to receive(:info)

        extra_partitions.each do |partition|
          expect(Gitlab::AppLogger).to receive(:info).with(
            hash_including(
              'message' => 'Detached Partition',
              'partition_name' => partition.partition_name,
              'concurrent' => true
            )
          )
        end

        detach
      end
    end

    # End-to-end safety net: everything above stubs the check, and the reasons themselves are covered
    # in detach_eligibility_spec.rb
    context 'when a partitioned table references the parent table' do
      let(:table) { :_test_gitlab_main_referenced_parent }
      let(:referencing_table) { :_test_gitlab_main_referencing_parent }
      let(:dynamic_schema) { Gitlab::Database::DYNAMIC_PARTITIONS_SCHEMA }

      let(:extra_partitions) do
        [100, 101].map do |partition_id|
          Gitlab::Database::Partitioning::MultipleNumericListPartition.new(
            table, [partition_id], partition_name: "#{table}_#{partition_id}"
          )
        end
      end

      def create_parent_table
        # The referencing table is partitioned on the same key and has nothing detached, so the two
        # partitions differ only in whether their counterpart is still attached: 101's is, 100's is not
        connection.execute(<<~SQL)
            CREATE TABLE #{table} (
              partition_id bigint NOT NULL,
              id bigserial NOT NULL,
              PRIMARY KEY (partition_id, id)
            ) PARTITION BY LIST (partition_id);

            CREATE TABLE #{dynamic_schema}.#{table}_100
              PARTITION OF #{table} FOR VALUES IN (100);

            CREATE TABLE #{dynamic_schema}.#{table}_101
              PARTITION OF #{table} FOR VALUES IN (101);

            CREATE TABLE #{referencing_table} (
              partition_id bigint NOT NULL,
              id bigserial NOT NULL,
              referenced_id bigint NOT NULL,
              PRIMARY KEY (partition_id, id),
              CONSTRAINT fk_test_referencing FOREIGN KEY (partition_id, referenced_id)
                REFERENCES #{table} (partition_id, id)
            ) PARTITION BY LIST (partition_id);

            CREATE TABLE #{dynamic_schema}.#{referencing_table}_101
              PARTITION OF #{referencing_table} FOR VALUES IN (101);
        SQL
      end

      it 'detaches only the partition that satisfies every condition' do
        detach

        expect(find_partitions(table).flatten).to contain_exactly("#{table}_101")
      end

      it 'keeps the cleanup record of the partition it detached' do
        detach

        expect(Postgresql::DetachedPartition.pluck(:table_name)).to contain_exactly("#{table}_100")
      end

      context 'when the eligible partition is awaiting FINALIZE' do
        before do
          mark_pending_detach("#{table}_100")
        end

        it 'defers it rather than failing the detach' do
          expect { detach }.not_to change { Postgresql::DetachedPartition.count }

          expect(find_partitions(table).flatten).to contain_exactly("#{table}_100", "#{table}_101")
        end
      end
    end
  end

  describe 'scheduling the drop of detached partitions' do
    around do |ex|
      travel_to(Date.parse('2021-06-23')) do
        ex.run
      end
    end

    subject(:detach) { detacher.detach(detacher.extra_partitions) }

    let(:partitioned_table_name) { :_test_gitlab_main_my_model_example_table }

    let(:connection) { ActiveRecord::Base.connection }
    let(:model) { my_model }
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

    it 'creates the appropriate PendingPartitionDrop entry' do
      detach

      pending_drop = Postgresql::DetachedPartition.find_by!(table_name: "#{partitioned_table_name}_202104")
      expect(pending_drop.drop_after).to eq(Time.current + described_class::RETAIN_DETACHED_PARTITIONS_FOR)
    end

    context 'when the partition already has a cleanup record' do
      # Stands in for a row left by an earlier concurrent detach attempt
      let!(:stale_record) do
        Postgresql::DetachedPartition.create!(table_name: "#{partitioned_table_name}_202104",
          drop_after: 1.day.from_now)
      end

      it 'deletes it before creating the new record' do
        detach

        expect(Postgresql::DetachedPartition.where(table_name: "#{partitioned_table_name}_202104"))
          .to contain_exactly(have_attributes(
            drop_after: Time.current + described_class::RETAIN_DETACHED_PARTITIONS_FOR
          ))
      end

      it 'keeps it when the detach fails' do
        allow(connection).to receive(:execute).and_call_original
        allow(connection).to receive(:execute).with(/DETACH PARTITION/).and_raise(ActiveRecord::StatementInvalid,
          'boom')

        expect { detach }.to raise_error(ActiveRecord::StatementInvalid, /boom/)

        # The delete and create share the failed detach's transaction, so both roll back
        expect(Postgresql::DetachedPartition.all).to contain_exactly(stale_record)
      end
    end

    context 'when the model overrides the detached partition retention period' do
      let(:my_model) do
        Class.new(ApplicationRecord) do
          include PartitionedTable

          partitioned_by :created_at, strategy: :monthly, retain_for: 1.month,
            retain_detached_partitions_for: 3.days
        end
      end

      it 'uses the model-specific retention period for the drop_after timestamp' do
        detach

        pending_drop = Postgresql::DetachedPartition.find_by!(table_name: "#{partitioned_table_name}_202104")
        expect(pending_drop.drop_after).to eq(Time.current + 3.days)
      end
    end

    context 'when the model is the target of a foreign key' do
      before do
        connection.execute(<<~SQL)
          create unique index idx_for_fk ON #{partitioned_table_name}(created_at);

          create table _test_gitlab_main_referencing_table (
            id bigserial primary key not null,
            referencing_created_at timestamptz references #{partitioned_table_name}(created_at)
          );
        SQL
      end

      # A range-partitioned parent is outside what the eligibility check supports, so a partition
      # of one that is referenced can never be detached
      it 'logs an error and detaches nothing' do
        allow(Gitlab::AppLogger).to receive(:error)
        expect(Gitlab::AppLogger).to receive(:error)
          .with(hash_including('blocker_reason' => :unsupported_partition_key))
          .at_least(:once)

        expect { detach }.not_to change { find_partitions(my_model.table_name).size }
      end
    end

    context 'when scheduling partition drops for large partitions' do
      before do
        stub_const("#{described_class}::MAX_PARTITION_SIZE", 1.byte)

        connection.execute(<<~SQL)
            INSERT INTO #{partitioned_table_name} (created_at) VALUES ('2021-04-15');
        SQL
      end

      it 'schedules large partitions for weekend drops' do
        next_saturday = Date.parse('2021-07-03')

        expect(Postgresql::DetachedPartition).to receive(:create!)
          .with(table_name: "#{partitioned_table_name}_202104", drop_after: next_saturday)

        detach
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
end
