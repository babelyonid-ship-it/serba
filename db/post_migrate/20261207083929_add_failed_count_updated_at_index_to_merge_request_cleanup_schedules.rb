# frozen_string_literal: true

class AddFailedCountUpdatedAtIndexToMergeRequestCleanupSchedules < Gitlab::Database::Migration[2.4]
  disable_ddl_transaction!

  milestone '19.7'

  # Reversibility tested by rolling back and reapplying the migration.
  INDEX_NAME = 'idx_mr_cleanup_schedules_failed_on_failed_count_updated_at'

  def up
    add_concurrent_index :merge_request_cleanup_schedules, [:failed_count, :updated_at],
      where: 'status = 3', name: INDEX_NAME
  end

  def down
    remove_concurrent_index_by_name :merge_request_cleanup_schedules, INDEX_NAME
  end
end
