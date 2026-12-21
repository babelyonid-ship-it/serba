# frozen_string_literal: true

class AddIndexWorkItemDecisionsOnWorkItemIdAndId < Gitlab::Database::Migration[2.4]
  disable_ddl_transaction!
  milestone '19.7'

  INDEX_NAME = 'index_work_item_decisions_on_work_item_id_and_id'

  def up
    add_concurrent_index :work_item_decisions, [:work_item_id, :id], name: INDEX_NAME
  end

  def down
    # Reversibility tested with db:migrate:up and db:migrate:down
    remove_concurrent_index_by_name :work_item_decisions, INDEX_NAME
  end
end
