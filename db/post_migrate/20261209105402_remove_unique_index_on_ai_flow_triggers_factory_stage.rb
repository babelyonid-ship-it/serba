# frozen_string_literal: true

class RemoveUniqueIndexOnAiFlowTriggersFactoryStage < Gitlab::Database::Migration[2.4]
  milestone '19.7'

  disable_ddl_transaction!

  INDEX_NAME = 'index_ai_flow_triggers_on_project_id_and_factory_stage'

  def up
    remove_concurrent_index_by_name :ai_flow_triggers, INDEX_NAME
  end

  # @note Reversibility tested by running the up and down SQL on a Database Lab clone of gitlab-production-main.
  # @note Fails once a project has two managed triggers in one Stage. Remove the extra triggers first.
  def down
    add_concurrent_index :ai_flow_triggers, [:project_id, :factory_stage],
      unique: true, where: 'factory_stage IS NOT NULL', name: INDEX_NAME
  end
end
