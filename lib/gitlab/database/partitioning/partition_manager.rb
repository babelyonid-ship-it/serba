# frozen_string_literal: true

module Gitlab
  module Database
    module Partitioning
      # Syncs the partitions of a partitioned table under an exclusive lease: Creator adds
      # the missing ones, Detacher removes the extra ones, then Analyzer refreshes statistics.
      class PartitionManager
        include ::Gitlab::Utils::StrongMemoize

        LEASE_TIMEOUT = 1.hour
        MANAGEMENT_LEASE_KEY = 'database_partition_management_%s'

        def initialize(model, connection: nil)
          @model = model
          @connection = connection || model.connection
        end

        # @param analyze_tables_with_default_interval [Boolean] whether tables relying on DEFAULT_ANALYZE_INTERVAL
        #   get the whole-table ANALYZE. Only PartitionManagementWorker enables it, so the db:migrate
        #   path does not ANALYZE every never-analyzed default table synchronously.
        def sync_partitions(analyze: true, analyze_tables_with_default_interval: false)
          created_partitions = create_and_detach_partitions
          return unless analyze && created_partitions

          analyze_partitions(
            created_partitions, analyze_tables_with_default_interval: analyze_tables_with_default_interval
          )
        end

        def create_and_detach_partitions
          partitions_to_create = []
          partitions_to_detach = []

          Gitlab::AppLogger.info(log_payload(
            message: 'Checking state of dynamic postgres partitions',
            replica_mode: logical_replication_subscriber?
          ))

          only_with_exclusive_lease do
            model.partitioning_strategy.validate_and_fix unless logical_replication_subscriber?

            partitions_to_create = creator.missing_partitions
            partitions_to_detach = logical_replication_subscriber? ? [] : detacher.extra_partitions

            creator.create_partitions(partitions_to_create) unless partitions_to_create.empty?
            detacher.detach(partitions_to_detach) unless partitions_to_detach.empty?

            partitions_to_create
          end
        rescue ArgumentError => e
          Gitlab::ErrorTracking.track_and_raise_for_dev_exception(e)
          nil
        rescue StandardError => e
          Gitlab::AppLogger.error(
            log_payload(
              message: 'Failed to create / detach partition(s)',
              exception_class: e.class,
              exception_message: e.message,
              partitions_to_create: partitions_to_create.map(&:partition_name),
              partitions_to_detach: partitions_to_detach.map(&:partition_name)
            )
          )
          nil
        end

        def analyze_partitions(created_partitions, analyze_tables_with_default_interval: false)
          only_with_exclusive_lease do
            analyzer.run(created_partitions, analyze_tables_with_default_interval: analyze_tables_with_default_interval)
          end
        end

        private

        attr_reader :model, :connection

        delegate :log_payload, to: :context, private: true

        def creator
          Creator.new(context, logical_replication_subscriber: logical_replication_subscriber?)
        end
        strong_memoize_attr :creator

        def context
          Context.new(model, connection: connection)
        end
        strong_memoize_attr :context

        def detacher
          Detacher.new(context)
        end
        strong_memoize_attr :detacher

        def analyzer
          Analyzer.new(context)
        end
        strong_memoize_attr :analyzer

        # @note Overridden in EE: a database fed by logical replication only creates partitions.
        def logical_replication_subscriber?
          false
        end

        def only_with_exclusive_lease
          lease = Gitlab::ExclusiveLease.new(MANAGEMENT_LEASE_KEY % model.table_name, timeout: LEASE_TIMEOUT)

          yield if lease.try_obtain
        ensure
          lease&.cancel
        end
      end
    end
  end
end

Gitlab::Database::Partitioning::PartitionManager.prepend_mod
