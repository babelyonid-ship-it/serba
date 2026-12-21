# frozen_string_literal: true

module Gitlab
  module Database
    module Partitioning
      class PartitionManager
        # Creates and attaches the partitions a partitioned table is missing.
        class Creator
          include ::Gitlab::Utils::StrongMemoize
          include ::Gitlab::Database::MigrationHelpers::LooseForeignKeyHelpers

          def initialize(context, logical_replication_subscriber:)
            @context = context
            @logical_replication_subscriber = logical_replication_subscriber
          end

          def missing_partitions
            return [] unless connection.table_exists?(model.table_name)
            return model.partitioning_strategy.missing_partitions_for_replica if logical_replication_subscriber

            model.partitioning_strategy.missing_partitions.reject { |partition| cleanup_scheduled?(partition) }
          end

          def create_partitions(partitions)
            # with_lock_retries starts a requires_new transaction most of the time, but not on the last iteration
            with_lock_retries do
              connection.transaction(requires_new: false) do # so we open a transaction here if not already in progress
                create_partition_tables(partitions)
                attach_partition_tables(partitions)

                model.partitioning_strategy.after_adding_partitions unless logical_replication_subscriber
              end
            end
          end

          private

          delegate :model, :connection, :connection_name, :log_payload, :with_lock_retries, :identifier,
            to: :@context, private: true

          attr_reader :logical_replication_subscriber

          # @note Called by LooseForeignKeyHelpers
          def execute(sql)
            connection.execute(sql) # rubocop:disable Database/AvoidUsingConnectionExecute -- runs the helpers' trigger DDL
          end

          # @note Doesn't take any lock on the parent
          def create_partition_tables(partitions)
            partitions.each do |partition|
              connection.execute(partition.to_create_sql) # rubocop:disable Database/AvoidUsingConnectionExecute -- DDL has no ActiveRecord API
            end
          end

          # @note Takes a SHARE UPDATE EXCLUSIVE lock on the parent
          def attach_partition_tables(partitions)
            partitions.each do |partition|
              connection.execute(partition.to_attach_sql) # rubocop:disable Database/AvoidUsingConnectionExecute -- DDL has no ActiveRecord API
              process_created_partition(partition)
            end
          end

          def process_created_partition(partition)
            Gitlab::AppLogger.info(log_payload(message: 'Created partition', partition_name: partition.partition_name))

            lock_partitions_for_writes(partition) if should_lock_for_writes?

            attach_loose_foreign_key_trigger(partition) if parent_table_has_loose_foreign_key?
          end

          def cleanup_scheduled?(partition)
            detached_partition = Gitlab::Database::SharedModel.using_connection(connection) do
              Postgresql::DetachedPartition.find_by(table_name: partition.partition_name)
            end

            return false unless detached_partition && connection.table_exists?(identifier(partition))

            Gitlab::AppLogger.warn(log_payload(
              message: 'Deferred creating partition until its detached table is dropped',
              partition_name: partition.partition_name,
              drop_after: detached_partition.drop_after
            ))
            true
          end

          def should_lock_for_writes?
            Feature.enabled?(:automatic_lock_writes_on_table, type: :ops) && # rubocop:disable Gitlab/FeatureFlagWithoutActor -- ops kill-switch
              Gitlab::Database.database_mode == Gitlab::Database::MODE_MULTIPLE_DATABASES &&
              connection != model.connection
          end
          strong_memoize_attr :should_lock_for_writes?

          def lock_partitions_for_writes(partition)
            Gitlab::Database::LockWritesManager.new(
              table_name: identifier(partition),
              connection: connection,
              database_name: connection_name,
              with_retries: !connection.transaction_open?
            ).lock_writes
          end

          def attach_loose_foreign_key_trigger(partition)
            track_record_deletions_for_partition(identifier(partition), partition.table)
          end

          def parent_table_has_loose_foreign_key?
            has_loose_foreign_key?(model.table_name)
          end
          strong_memoize_attr :parent_table_has_loose_foreign_key?
        end
      end
    end
  end
end
