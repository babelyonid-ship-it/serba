# frozen_string_literal: true

module Gitlab
  module Database
    module Partitioning
      # The names of the partitioned tables a database holds in its current schema.
      module PartitionedTableNames
        extend self

        # @note The view only lists the current schema. A failed lookup returns no names, so the sync skips the
        #   models of that database until the next run instead of failing, and db:migrate still runs.
        def for(connection)
          Gitlab::Database::SharedModel.using_connection(connection) { PostgresPartitionedTable.pluck(:name).to_set }
        rescue StandardError => e
          Gitlab::ErrorTracking.track_exception(e, connection_name: connection.pool.db_config.name)
          Set.new
        end
      end
    end
  end
end
