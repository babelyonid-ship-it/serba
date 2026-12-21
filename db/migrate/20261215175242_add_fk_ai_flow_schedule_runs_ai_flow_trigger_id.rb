# frozen_string_literal: true

class AddFkAiFlowScheduleRunsAiFlowTriggerId < Gitlab::Database::Migration[2.4]
  milestone '19.8'
  disable_ddl_transaction!

  def up
    # rubocop:disable Migration/ForeignKeysToDestroyServiceTables, Lint/RedundantCopDisableDirective -- cascade is intended, see destroy_service_foreign_keys_todo.yml. The destroy service is EE-only, so the cop is silent in FOSS
    add_concurrent_foreign_key :ai_flow_schedule_runs, :ai_flow_triggers,
      column: :ai_flow_trigger_id, on_delete: :cascade
    # rubocop:enable Migration/ForeignKeysToDestroyServiceTables, Lint/RedundantCopDisableDirective
  end

  def down
    with_lock_retries do
      remove_foreign_key_if_exists :ai_flow_schedule_runs, column: :ai_flow_trigger_id
    end
  end
end
