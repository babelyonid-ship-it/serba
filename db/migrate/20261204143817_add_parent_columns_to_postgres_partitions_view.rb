# frozen_string_literal: true

class AddParentColumnsToPostgresPartitionsView < Gitlab::Database::Migration[2.4]
  milestone '19.7'

  def up
    replace_view(', parent_namespace.nspname AS parent_schema, parent_class.relname AS parent_name')
  end

  # @note Reversibility tested on the main and ci test databases: down then up leaves db/structure.sql unchanged.
  def down
    execute('DROP VIEW postgres_partitions')
    replace_view
  end

  private

  # @note PostgresPartition.for_parent_table reads the view columns from the schema cache.
  def replace_view(extra_columns = '')
    create_view(extra_columns)
    connection.schema_cache.clear_data_source_cache!('postgres_partitions')
  end

  def create_view(extra_columns)
    execute(<<~SQL)
      CREATE OR REPLACE VIEW postgres_partitions AS
      SELECT
        pg_namespace.nspname::text || '.'::text || pg_class.relname::text AS identifier,
        pg_class.oid,
        pg_namespace.nspname AS schema,
        pg_class.relname AS name,
        parent_namespace.nspname::text || '.'::text || parent_class.relname::text AS parent_identifier,
        pg_get_expr(pg_class.relpartbound, pg_inherits.inhrelid) AS condition,
        pg_inherits.inhdetachpending AS pending_detach#{extra_columns}
      FROM pg_class
      INNER JOIN pg_namespace ON pg_namespace.oid = pg_class.relnamespace
      INNER JOIN pg_inherits ON pg_class.oid = pg_inherits.inhrelid
      INNER JOIN pg_class parent_class ON pg_inherits.inhparent = parent_class.oid
      INNER JOIN pg_namespace parent_namespace ON parent_class.relnamespace = parent_namespace.oid
      WHERE pg_class.relispartition
        AND pg_namespace.nspname IN (current_schema(), 'gitlab_partitions_dynamic', 'gitlab_partitions_static');
    SQL
  end
end
