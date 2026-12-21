# frozen_string_literal: true

class RemoveBuildsIdRangeFromCiPartitions < Gitlab::Database::Migration[2.4]
  milestone '19.8'

  disable_ddl_transaction!

  TABLE_NAME = :ci_partitions
  CONSTRAINT_NAME = 'check_ci_partitions_builds_id_range_no_overlap'

  def up
    with_lock_retries do
      remove_column TABLE_NAME, :builds_id_range, if_exists: true
    end
  end

  # @note Reversibility tested by the `db:check-migrations` CI job (`db:migrate:down`, then a `structure.sql` diff).
  def down
    with_lock_retries do
      add_column TABLE_NAME, :builds_id_range, :int8range, if_not_exists: true

      execute(<<~SQL)
        ALTER TABLE #{TABLE_NAME}
          ADD CONSTRAINT #{CONSTRAINT_NAME}
          EXCLUDE USING gist (builds_id_range WITH &&)
          WHERE (builds_id_range IS NOT NULL)
      SQL
    end
  end
end
