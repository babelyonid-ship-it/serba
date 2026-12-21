# frozen_string_literal: true

module Gitlab
  module Database
    module Partitioning
      class PartitionManager
        # Shared state of the steps a PartitionManager runs.
        class Context
          attr_reader :model, :connection, :connection_name

          def initialize(model, connection:)
            @model = model
            @connection = connection
            @connection_name = connection.pool.db_config.name
          end

          # @note Every step logs under the PartitionManager class_name, as before the split.
          def log_payload(**params)
            {
              Labkit::Fields::CLASS_NAME => PartitionManager.name,
              table_name: model.table_name,
              connection_name: connection_name
            }.merge(params).stringify_keys
          end

          def with_lock_retries(&block)
            Gitlab::Database::Partitioning::WithPartitioningLockRetries.new(
              klass: PartitionManager,
              logger: Gitlab::AppLogger,
              connection: connection,
              extra_log_params: { table_name: model.table_name }
            ).run(raise_on_exhaustion: true, &block)
          end

          def identifier(partition)
            "#{Gitlab::Database::DYNAMIC_PARTITIONS_SCHEMA}.#{partition.partition_name}"
          end
        end
      end
    end
  end
end
