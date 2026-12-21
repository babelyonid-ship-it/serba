# frozen_string_literal: true

module Gitlab
  module Database
    module Partitioning
      class PartitionManager
        # Detaches the partitions a partitioned table no longer retains, and schedules their drop.
        class Detacher
          include ::Gitlab::Utils::StrongMemoize

          RETAIN_DETACHED_PARTITIONS_FOR = 1.week
          MAX_PARTITION_SIZE = 150.gigabytes
          DETACH_DEFERRAL_GRACE = 2.weeks

          def initialize(context)
            @context = context
          end

          def extra_partitions
            return [] unless connection.table_exists?(model.table_name)

            model.partitioning_strategy.extra_partitions
          end

          def detach(partitions)
            detachable = partitions.select { |p| detachable?(p) }
            return if detachable.empty?

            # CONCURRENTLY cannot run in a transaction
            return detachable.each { |p| detach_one_partition(p, concurrently: true) } if detach_concurrently?

            # with_lock_retries starts a requires_new transaction most of the time, but not on the last iteration
            with_lock_retries do
              connection.transaction(requires_new: false) do # so we open a transaction here if not already in progress
                detachable.each { |p| detach_one_partition(p) }
              end
            end
          end

          private

          delegate :model, :connection, :log_payload, :with_lock_retries, :identifier, to: :@context, private: true

          def detach_one_partition(partition, concurrently: false)
            schedule_detached_partition_cleanup(partition)

            # rubocop:disable Database/AvoidUsingConnectionExecute -- DETACH PARTITION has no ActiveRecord API
            connection.execute partition.to_detach_sql(concurrently: concurrently)
            # rubocop:enable Database/AvoidUsingConnectionExecute

            Gitlab::AppLogger.info(log_payload(
              message: 'Detached Partition',
              partition_name: partition.partition_name,
              concurrent: concurrently
            ))
          end

          def detach_concurrently?
            model.partitioning_strategy.detach_concurrently?
          end
          strong_memoize_attr :detach_concurrently?

          def detachable?(partition)
            check = DetachEligibility.new(partition, connection: connection, detach_concurrently: detach_concurrently?)
            return true if check.detachable?

            log_detach_blocker(partition, check.blocker)
            log_long_detach_deferral(partition, check.blocker)
            false
          rescue ActiveRecord::StatementInvalid => e
            log_detach_blocker(partition, DetachEligibility::Blocker.new(
              reason: :database_error, level: :error, details: { exception_message: e.message }
            ))
            false
          end

          def log_detach_blocker(partition, blocker)
            payload = log_payload(
              message: blocker.level == :error ? 'Cannot detach partition' : 'Deferred detaching partition',
              blocker_reason: blocker.reason,
              partition_name: partition.partition_name,
              **blocker.details
            )

            case blocker.level
            when :warn
              Gitlab::AppLogger.warn(payload)
            when :error
              Gitlab::AppLogger.error(payload)
            else
              Gitlab::AppLogger.info(payload)
            end
          end

          # @note A long detach deferral signals that a referencing table may not be
          #   configured to detach its own partitions, which nothing else reports.
          def log_long_detach_deferral(partition, blocker)
            return if blocker.level == :error

            duration = deferral_duration(partition)
            return unless duration && duration > max_detach_deferral

            Gitlab::AppLogger.warn(log_payload(
              message: 'Detach deferred for too long',
              partition_name: partition.partition_name,
              blocker_reason: blocker.reason,
              deferral_duration_s: duration
            ))
          end

          def deferral_duration(partition)
            detachable_since = model.partitioning_strategy.detachable_since(partition)
            return unless detachable_since

            ::Time.current - detachable_since
          end

          # @note A referencing partition detaches, waits out a retention period of its own, then drops
          #   on a later run (it could be delayed until the weekend if it exceeds MAX_PARTITION_SIZE),
          #   so DETACH_DEFERRAL_GRACE must account for this timing.
          def max_detach_deferral
            detached_partition_retention_period + DETACH_DEFERRAL_GRACE
          end

          def schedule_detached_partition_cleanup(partition)
            identifier = identifier(partition)
            retention = detached_partition_retention_period

            connection.transaction do
              # A failed concurrent detach keeps its row, so we clean them up before adding a new one
              Postgresql::DetachedPartition.where(table_name: partition.partition_name).delete_all

              if above_threshold?(identifier)
                Postgresql::DetachedPartition.create!(
                  table_name: partition.partition_name,
                  drop_after: retention.from_now.next_occurring(:saturday)
                )
              else
                Postgresql::DetachedPartition.create!(
                  table_name: partition.partition_name,
                  drop_after: retention.from_now
                )
              end
            end
          end

          def detached_partition_retention_period
            model.partitioning_strategy.try(:retain_detached_partitions_for) || RETAIN_DETACHED_PARTITIONS_FOR
          end

          def above_threshold?(identifier)
            Gitlab::Database::SharedModel.using_connection(connection) do
              Gitlab::Database::PostgresPartition
                .for_identifier(identifier)
                .above_threshold(MAX_PARTITION_SIZE)
                .exists?
            end
          end
        end
      end
    end
  end
end
