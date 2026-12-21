# frozen_string_literal: true

class AddDuoWorkflowsSessionFileStatesNamespaceIdShardingKeyTrigger < Gitlab::Database::Migration[2.4]
  milestone '19.7'

  def up
    install_sharding_key_assignment_trigger(
      table: :duo_workflows_session_file_states,
      sharding_key: :namespace_id,
      parent_table: :duo_workflows_session_files,
      parent_sharding_key: :namespace_id,
      foreign_key: :duo_workflows_session_file_id
    )
  end

  def down
    remove_sharding_key_assignment_trigger(
      table: :duo_workflows_session_file_states,
      sharding_key: :namespace_id,
      parent_table: :duo_workflows_session_files,
      parent_sharding_key: :namespace_id,
      foreign_key: :duo_workflows_session_file_id
    )
  end
end
