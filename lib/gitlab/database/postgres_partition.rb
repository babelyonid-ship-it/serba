# frozen_string_literal: true

module Gitlab
  module Database
    class PostgresPartition < SharedModel
      LIST_PARTITION_PATTERN = /FOR VALUES IN \(([^)]+)\)/
      DEFAULT_CONDITION = 'DEFAULT'

      self.primary_key = :identifier

      belongs_to :postgres_partitioned_table, foreign_key: 'parent_identifier', primary_key: 'identifier'

      # identifier includes the partition schema.
      # For example 'gitlab_partitions_static.events_03', or 'gitlab_partitions_dynamic.logs_03'
      scope :for_identifier, ->(identifier) do
        unless Gitlab::Database::FULLY_QUALIFIED_IDENTIFIER.match?(identifier)
          raise ArgumentError, "Partition name is not fully qualified with a schema: #{identifier}"
        end

        where(primary_key => identifier)
      end

      scope :by_identifier, ->(identifier) do
        for_identifier(identifier).first!
      end

      # Filter on the parent catalog columns so PostgreSQL can use their indexes.
      scope :for_parent_table, ->(parent_table) do
        schema, table =
          Database::FULLY_QUALIFIED_IDENTIFIER.match?(parent_table) ? parent_table.to_s.split('.') : [nil, parent_table]

        # @todo Remove the fallback after the 19.8 required stop: https://gitlab.com/gitlab-org/gitlab/-/issues/645227
        # Migrations older than the view migration see the view without the parent columns.
        if parent_columns?
          where(parent_name: table.to_s)
            .where('postgres_partitions.parent_schema = COALESCE(?, current_schema())', schema)
            .order(:name)
        else
          where("parent_identifier = concat(COALESCE(?, current_schema()), '.', ?)", schema, table.to_s).order(:name)
        end
      end

      scope :with_parent_tables, ->(parent_tables) do
        parent_identifiers = parent_tables.map { |name| "#{connection.current_schema}.#{name}" }

        where(parent_identifier: parent_identifiers).order(:name)
      end

      # Postgres quotes the bound literal for a bigint or smallint key but not for an
      # integer one, so we match the value as a whole word rather than assume one form.
      scope :with_list_constraint, ->(value) do
        where(sanitize_sql_for_conditions(['condition ~ ?', "^FOR VALUES IN \\(.*\\m#{value.to_i}\\M"]))
      end

      # A DEFAULT partition declares no bound, so it absorbs
      # every value the explicit partitions do not claim.
      scope :default_partition, -> { where(condition: DEFAULT_CONDITION) }

      scope :pending_detach, -> { where(pending_detach: true) }

      scope :above_threshold, ->(threshold) do
        where('pg_total_relation_size(identifier) > ?', threshold)
      end

      # @note Use the schema cache of the connection, not column_names: main and ci migrate one after the other.
      #   Read it inside load_balancer.read so an offline replica fails over (see Reflection#cached_column_exists?).
      def self.parent_columns?
        connection.load_balancer.read do |conn|
          conn.schema_cache.columns_hash(table_name).key?('parent_name')
        end
      end

      def self.partition_exists?(table_name)
        where("identifier = concat(current_schema(), '.', ?)", table_name).exists?
      end

      def self.legacy_partition_exists?(table_name)
        result = connection.select_value(<<~SQL)
          SELECT true FROM pg_class
          WHERE relname = '#{table_name}'
          AND relispartition = true;
        SQL

        !!result
      end

      def to_s
        name
      end

      def list_partition_ids
        return [] if condition.blank?

        match = condition.match(LIST_PARTITION_PATTERN)
        return [] unless match

        match[1].scan(/\d+/).map(&:to_i)
      end
    end
  end
end
