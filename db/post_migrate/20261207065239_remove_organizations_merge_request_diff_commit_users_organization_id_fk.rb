# frozen_string_literal: true

class RemoveOrganizationsMergeRequestDiffCommitUsersOrganizationIdFk < Gitlab::Database::Migration[2.4]
  milestone '19.7'
  disable_ddl_transaction!

  FOREIGN_KEY_NAME = "fk_87f203759e"

  def up
    with_lock_retries do
      remove_foreign_key_if_exists(:merge_request_diff_commit_users, :organizations,
        name: FOREIGN_KEY_NAME, reverse_lock_order: true)
    end
  end

  def down
    add_concurrent_foreign_key(:merge_request_diff_commit_users, :organizations,
      name: FOREIGN_KEY_NAME, column: :organization_id,
      target_column: :id, on_delete: :cascade)
  end
end
