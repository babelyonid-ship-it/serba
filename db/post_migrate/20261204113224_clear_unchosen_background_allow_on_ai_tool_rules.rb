# frozen_string_literal: true

class ClearUnchosenBackgroundAllowOnAiToolRules < Gitlab::Database::Migration[2.4]
  milestone '19.7'

  disable_ddl_transaction!
  restrict_gitlab_migration gitlab_schema: :gitlab_main_org

  BATCH_SIZE = 1_000
  ALLOW = 0
  ASK = 1
  DENY = 2

  COPIED_FROM_GROUP_RULE = <<~SQL
    EXISTS (
      SELECT 1 FROM ai_tool_rules group_rules
      WHERE group_rules.namespace_id = ai_tool_rules.namespace_id
        AND group_rules.project_id IS NULL
        AND group_rules.tool_name = ai_tool_rules.tool_name
        AND group_rules.web_access = ai_tool_rules.web_access
        AND group_rules.background_access = #{ALLOW}
    )
  SQL

  # @note From 19.3 to 19.4 the project rules page saved every field it showed, so Background got an Allow
  #   no admin chose. Clearing it keeps the Cloud access Ask or Deny blocking background flows.
  def up
    define_batchable_model('ai_tool_rules').each_batch(of: BATCH_SIZE) do |batch|
      batch
        .where.not(project_id: nil)
        .where.not(local_access: nil)
        .where(background_access: ALLOW, web_access: [ASK, DENY])
        .where.not(COPIED_FROM_GROUP_RULE)
        .update_all(background_access: nil, updated_at: Time.current)
    end
  end

  def down
    # no-op: cleared rows can't be told apart from rows whose background_access was already NULL
  end
end
