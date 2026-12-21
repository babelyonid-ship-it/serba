# frozen_string_literal: true

class CreateAiFlowScheduleRuns < Gitlab::Database::Migration[2.4]
  milestone '19.8'

  def change
    create_table :ai_flow_schedule_runs do |t|
      t.bigint :project_id, null: false
      t.bigint :ai_flow_trigger_id, null: false
      t.datetime_with_timezone :created_at, null: false
      t.integer :reason, null: false, limit: 2

      t.index [:ai_flow_trigger_id, :created_at, :id],
        name: 'index_ai_flow_schedule_runs_on_trigger_id_created_at_id'
    end
  end
end
