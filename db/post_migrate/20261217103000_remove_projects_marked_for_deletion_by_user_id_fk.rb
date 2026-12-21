# frozen_string_literal: true

class RemoveProjectsMarkedForDeletionByUserIdFk < Gitlab::Database::Migration[2.4]
  milestone '19.8'

  disable_ddl_transaction!

  def up
    # The key exists under a generated name on upgraded instances only, so look it up by column.
    with_lock_retries do
      remove_foreign_key_if_exists(:projects, :users, column: :marked_for_deletion_by_user_id, reverse_lock_order: true)
    end
  end

  def down
    # no-op: the loose foreign key on this column replaces the real one
  end
end
