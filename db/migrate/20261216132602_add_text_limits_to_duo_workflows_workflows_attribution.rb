# frozen_string_literal: true

class AddTextLimitsToDuoWorkflowsWorkflowsAttribution < Gitlab::Database::Migration[2.4]
  disable_ddl_transaction!

  milestone '19.8'

  def up
    add_text_limit :duo_workflows_workflows, :software_factory_trigger_key, 64
    add_text_limit :duo_workflows_workflows, :trigger_event_action, 255
  end

  def down
    remove_text_limit :duo_workflows_workflows, :trigger_event_action
    remove_text_limit :duo_workflows_workflows, :software_factory_trigger_key
  end
end
