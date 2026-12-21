# frozen_string_literal: true

class AddSoftwareFactoryAttributionToDuoWorkflowsWorkflows < Gitlab::Database::Migration[2.4]
  milestone '19.8'

  def change
    # No defaults: 0 is the `triage` Stage, so a default would label every session triage.
    add_column :duo_workflows_workflows, :software_factory_stage, :integer, limit: 2, null: true
    # rubocop:disable Migration/AddLimitToTextColumns -- limits are added in the next migration
    add_column :duo_workflows_workflows, :software_factory_trigger_key, :text, null: true
    add_column :duo_workflows_workflows, :trigger_event_action, :text, null: true
    # rubocop:enable Migration/AddLimitToTextColumns
  end
end
