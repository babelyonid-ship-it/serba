# frozen_string_literal: true

class RemoveDuoWorkflowsWorkflowsItemVersionIdIndex < Gitlab::Database::Migration[2.4]
  disable_ddl_transaction!
  milestone '19.8'

  TABLE = :duo_workflows_workflows
  INDEX_NAME = 'index_duo_workflows_workflows_on_ai_catalog_item_version_id'

  # @note Redundant with the composite index that leads with the same column.
  def up
    remove_concurrent_index_by_name TABLE, INDEX_NAME
  end

  # @note Reversibility tested with db:migrate and db:rollback STEP=2 on a local GDK database.
  def down
    add_concurrent_index TABLE, :ai_catalog_item_version_id, name: INDEX_NAME
  end
end
