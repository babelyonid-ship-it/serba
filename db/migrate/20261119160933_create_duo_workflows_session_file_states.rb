# frozen_string_literal: true

class CreateDuoWorkflowsSessionFileStates < Gitlab::Database::Migration[2.4]
  disable_ddl_transaction!

  milestone '19.7'

  VERIFICATION_STATE_INDEX_NAME = "index_duo_workflows_session_file_states_on_verification_state"
  PENDING_VERIFICATION_INDEX_NAME = "index_duo_workflows_session_file_states_pending_verification"
  FAILED_VERIFICATION_INDEX_NAME = "index_duo_workflows_session_file_states_failed_verification"
  NEEDS_VERIFICATION_INDEX_NAME = "index_duo_workflows_session_file_states_needs_verification_id"
  CHECKSUM_SIZE_CONSTRAINT_NAME = "check_duo_workflows_session_file_states_checksum_size"
  VERIFICATION_STARTED_INDEX_NAME = "index_duo_workflows_session_file_states_on_verification_started"

  def up
    create_table :duo_workflows_session_file_states, if_not_exists: true do |t|
      t.datetime_with_timezone :verification_started_at
      t.datetime_with_timezone :verification_retry_at
      t.datetime_with_timezone :verified_at
      t.references :duo_workflows_session_file,
        null: false,
        index: { unique: true, name: 'index_duo_workflows_session_file_states_on_session_file_id' },
        foreign_key: { on_delete: :cascade }
      t.bigint :project_id
      t.bigint :namespace_id
      t.integer :verification_state, default: 0, limit: 2, null: false
      t.integer :verification_retry_count, default: 0, limit: 2, null: false
      t.binary :verification_checksum, using: 'verification_checksum::bytea'
      t.text :verification_failure, limit: 255

      # Geo stores at most a hex-encoded SHA256 checksum here (64 bytes).
      t.check_constraint 'octet_length(verification_checksum) <= 64', name: CHECKSUM_SIZE_CONSTRAINT_NAME

      t.index :verification_state, name: VERIFICATION_STATE_INDEX_NAME
      t.index :verified_at,
        where: "(verification_state = 0)",
        order: { verified_at: 'ASC NULLS FIRST' },
        name: PENDING_VERIFICATION_INDEX_NAME
      t.index :verification_retry_at,
        where: "(verification_state = 3)",
        order: { verification_retry_at: 'ASC NULLS FIRST' },
        name: FAILED_VERIFICATION_INDEX_NAME
      t.index [:duo_workflows_session_file_id, :verification_started_at],
        where: "(verification_state = 1)",
        name: VERIFICATION_STARTED_INDEX_NAME
      t.index :duo_workflows_session_file_id,
        where: "((verification_state = 0) OR (verification_state = 3))",
        name: NEEDS_VERIFICATION_INDEX_NAME
      t.index :project_id
      t.index :namespace_id
    end

    add_multi_column_not_null_constraint(:duo_workflows_session_file_states, :project_id, :namespace_id)
  end

  def down
    drop_table :duo_workflows_session_file_states
  end
end
