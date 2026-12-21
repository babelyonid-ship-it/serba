# frozen_string_literal: true

class AddIndexMergeRequestAssigneesOnUserIdProjectIdAndMrId < Gitlab::Database::Migration[2.4]
  milestone '19.7'

  disable_ddl_transaction!

  INDEX_NAME = 'index_merge_request_assignees_on_user_id_project_id_and_mr_id'

  def up
    add_concurrent_index :merge_request_assignees, [:user_id, :project_id, :merge_request_id], name: INDEX_NAME
  end

  def down
    remove_concurrent_index_by_name :merge_request_assignees, INDEX_NAME
  end
end
