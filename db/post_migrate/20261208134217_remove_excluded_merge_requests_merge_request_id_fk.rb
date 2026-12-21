# frozen_string_literal: true

class RemoveExcludedMergeRequestsMergeRequestIdFk < Gitlab::Database::Migration[2.4]
  disable_ddl_transaction!
  milestone '19.7'

  TABLE_NAME = :excluded_merge_requests
  TARGET_TABLE_NAME = :merge_requests
  FK_NAME = :fk_rails_8c973feffa

  def up
    with_lock_retries do
      remove_foreign_key_if_exists TABLE_NAME, TARGET_TABLE_NAME, column: :merge_request_id, name: FK_NAME
    end
  end

  def down
    add_concurrent_foreign_key TABLE_NAME, TARGET_TABLE_NAME,
      column: :merge_request_id, on_delete: :cascade, name: FK_NAME
  end
end
