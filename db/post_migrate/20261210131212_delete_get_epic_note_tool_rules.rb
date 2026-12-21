# frozen_string_literal: true

class DeleteGetEpicNoteToolRules < Gitlab::Database::Migration[2.4]
  milestone '19.7'

  disable_ddl_transaction!
  restrict_gitlab_migration gitlab_schema: :gitlab_main_org

  # The catalog retired get_epic_note, so admins can no longer see or delete these rules,
  # and resolution already ignores them. This removes the inert rows. No rule on it ever
  # gated a call: the Duo Workflow Service tool was removed before tool rules existed.
  TOOL_NAME = 'get_epic_note'
  BATCH_SIZE = 100
  # Every column needed to re-insert a deleted row from the logs.
  LOGGED_COLUMNS = %i[
    id namespace_id project_id tool_source tool_arguments
    web_access local_access background_access messaging_access created_at
  ].freeze

  class MigrationAiToolRule < MigrationRecord
    include EachBatch

    self.table_name = 'ai_tool_rules'
  end

  def up
    MigrationAiToolRule.where(tool_name: TOOL_NAME).each_batch(of: BATCH_SIZE) do |relation|
      relation.pluck(*LOGGED_COLUMNS).each do |values|
        row = LOGGED_COLUMNS.zip(values).to_h

        Gitlab::AppLogger.info(
          message: 'Deleted ai_tool_rules row for retired tool get_epic_note',
          ai_tool_rule_id: row[:id],
          deleted_rule: row.except(:id, :namespace_id, :project_id),
          Labkit::Fields::GL_NAMESPACE_ID => row[:namespace_id],
          Labkit::Fields::GL_PROJECT_ID => row[:project_id]
        )
      end

      relation.delete_all
    end
  end

  def down
    # no-op: deleted rules can't be restored, and the tool no longer exists to govern
  end
end
