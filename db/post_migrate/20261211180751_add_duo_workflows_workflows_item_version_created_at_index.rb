# frozen_string_literal: true

class AddDuoWorkflowsWorkflowsItemVersionCreatedAtIndex < Gitlab::Database::Migration[2.4]
  disable_ddl_transaction!
  milestone '19.8'

  TABLE = :duo_workflows_workflows
  INDEX_NAME = 'index_duo_workflows_workflows_on_item_version_id_created_at'

  # @note ai_catalog_item_version_id leads, so fk_379e8a8741 stays covered.
  def up
    # rubocop:disable Migration/PreventIndexCreation -- https://gitlab.com/gitlab-org/database-team/team-tasks/-/work_items/704
    add_concurrent_index TABLE, [:ai_catalog_item_version_id, :created_at],
      include: [:project_id], name: INDEX_NAME
    # rubocop:enable Migration/PreventIndexCreation
  end

  # @note Reversibility tested with db:migrate and db:rollback STEP=2 on a local GDK database.
  # @note Roll back 20261211180755 first, or this index is the last one covering fk_379e8a8741.
  def down
    remove_concurrent_index_by_name TABLE, INDEX_NAME
  end
end
