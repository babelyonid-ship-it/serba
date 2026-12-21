# frozen_string_literal: true

class AddPartialIndexOnWorkflowWorkItemsCreatedLinks < Gitlab::Database::Migration[2.4]
  # Reversibility: tested with db:migrate:down and db:migrate:up; the output is in the MR description.
  disable_ddl_transaction!
  milestone '19.8'

  TABLE_NAME = :duo_workflows_workflow_work_items
  INDEX_NAME = 'index_duo_wf_wf_wi_on_work_item_id_created'
  # link_type 1 is WorkflowWorkItem link_type :created
  CONDITION = 'link_type = 1'

  def up
    add_concurrent_index TABLE_NAME, :work_item_id, where: CONDITION, name: INDEX_NAME
  end

  def down
    remove_concurrent_index_by_name TABLE_NAME, INDEX_NAME
  end
end
