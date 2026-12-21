# frozen_string_literal: true

module Gitlab
  module Database
    module Partitioning
      # A partitioned table registered by name, without an ActiveRecord model of its own.
      class TableWithoutModel < Gitlab::Database::SharedModel
        include PartitionedTable

        def self.for_table(table_name:, partitioned_column:, strategy:, limit_connection_names: nil, **strategy_args)
          Class.new(self).tap do |klass|
            klass.table_name = table_name
            klass.partitioned_by(partitioned_column, strategy: strategy, **strategy_args)
            klass.limit_connection_names = limit_connection_names
          end
        end
      end
    end
  end
end
