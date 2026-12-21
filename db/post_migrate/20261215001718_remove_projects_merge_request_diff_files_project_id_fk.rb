# frozen_string_literal: true

class RemoveProjectsMergeRequestDiffFilesProjectIdFk < Gitlab::Database::Migration[2.4]
  include Gitlab::Database::PartitioningMigrationHelpers

  milestone '19.8'
  disable_ddl_transaction!

  FOREIGN_KEY_NAME = "fk_rails_ebcce501f5"

  def up
    remove_partitioned_foreign_key(:merge_request_diff_files, :projects,
      name: FOREIGN_KEY_NAME, reverse_lock_order: true)
  end

  # @note Re-added NOT VALID on each partition: validating would scan the whole table and fail on rows the loose
  #   foreign key has not cleaned up yet. Reversibility tested locally with db:migrate:down:main.
  def down
    add_concurrent_partitioned_foreign_key(:merge_request_diff_files, :projects,
      name: FOREIGN_KEY_NAME, column: :project_id,
      target_column: :id, on_delete: :cascade, validate: false)
  end
end
