# frozen_string_literal: true

class AddSoftwareFactoryAttributionToSiphonDuoWorkflowsWorkflows < ClickHouse::Migration
  def up
    execute <<~SQL
    ALTER TABLE siphon_duo_workflows_workflows
      ADD COLUMN IF NOT EXISTS software_factory_stage Nullable(Int16),
      ADD COLUMN IF NOT EXISTS software_factory_trigger_key LowCardinality(Nullable(String)),
      ADD COLUMN IF NOT EXISTS trigger_event_action LowCardinality(Nullable(String));
    SQL
  end

  def down
    execute <<~SQL
    ALTER TABLE siphon_duo_workflows_workflows
      DROP COLUMN IF EXISTS software_factory_stage,
      DROP COLUMN IF EXISTS software_factory_trigger_key,
      DROP COLUMN IF EXISTS trigger_event_action;
    SQL
  end
end
