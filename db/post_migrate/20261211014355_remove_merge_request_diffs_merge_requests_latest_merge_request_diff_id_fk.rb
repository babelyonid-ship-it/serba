# frozen_string_literal: true

class RemoveMergeRequestDiffsMergeRequestsLatestMergeRequestDiffIdFk < Gitlab::Database::Migration[2.4]
  milestone '19.8'
  disable_ddl_transaction!

  FOREIGN_KEY_NAME = "fk_06067f5644"

  def up
    with_lock_retries do
      remove_foreign_key_if_exists(:merge_requests, :merge_request_diffs,
        name: FOREIGN_KEY_NAME, reverse_lock_order: true)
    end
  end

  # @note Re-added NOT VALID: validating would scan the whole table and fail on pointers the loose
  #   foreign key has not nullified yet. Reversibility tested locally with db:migrate:down:main.
  def down
    add_concurrent_foreign_key(:merge_requests, :merge_request_diffs,
      name: FOREIGN_KEY_NAME, column: :latest_merge_request_diff_id,
      target_column: :id, on_delete: :nullify, validate: false)
  end
end
