# frozen_string_literal: true

class RemoveProjectsMergeRequestDiffDetailsProjectIdFk < Gitlab::Database::Migration[2.4]
  milestone '19.7'
  disable_ddl_transaction!

  FOREIGN_KEY_NAME = "fk_63097c0adc"

  def up
    with_lock_retries do
      remove_foreign_key_if_exists(:merge_request_diff_details, :projects,
        name: FOREIGN_KEY_NAME, reverse_lock_order: true)
    end
  end

  def down
    add_concurrent_foreign_key(:merge_request_diff_details, :projects,
      name: FOREIGN_KEY_NAME, column: :project_id,
      target_column: :id, on_delete: :cascade)
  end
end
