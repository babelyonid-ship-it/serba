# frozen_string_literal: true

class CreateDuoWorkflowsSessionFileRegistry < Gitlab::Database::Migration[2.4]
  milestone '19.7'

  def change
    create_table :duo_workflows_session_file_registry, id: :bigserial, if_not_exists: true do |t|
      t.bigint :duo_workflows_session_file_id, null: false
      t.datetime_with_timezone :created_at, null: false
      t.datetime_with_timezone :last_synced_at
      t.datetime_with_timezone :retry_at
      t.datetime_with_timezone :verified_at
      t.datetime_with_timezone :verification_started_at
      t.datetime_with_timezone :verification_retry_at
      t.integer :state, default: 0, null: false, limit: 2
      t.integer :verification_state, default: 0, null: false, limit: 2
      t.integer :retry_count, default: 0, limit: 2, null: false
      t.integer :verification_retry_count, default: 0, limit: 2, null: false
      t.boolean :checksum_mismatch, default: false, null: false
      t.binary :verification_checksum
      t.binary :verification_checksum_mismatched
      t.text :verification_failure, limit: 255
      t.text :last_sync_failure, limit: 255
      t.text :blob_path, limit: 1024

      t.index :duo_workflows_session_file_id,
        name: :index_duo_workflows_session_file_registry_on_session_file_id, unique: true
      t.index :retry_at
      t.index :state
      # To optimize performance of DuoWorkflowsSessionFileRegistry.verification_failed_batch
      t.index :verification_retry_at,
        name: :duo_workflows_session_file_registry_failed_verification,
        order: "NULLS FIRST",
        where: "((state = 2) AND (verification_state = 3))"
      # To optimize performance of DuoWorkflowsSessionFileRegistry.needs_verification_count
      t.index :verification_state,
        name: :duo_workflows_session_file_registry_needs_verification,
        where: "((state = 2) AND (verification_state = ANY (ARRAY[0, 3])))"
      # To optimize performance of DuoWorkflowsSessionFileRegistry.verification_pending_batch
      t.index :verified_at,
        name: :duo_workflows_session_file_registry_pending_verification,
        order: "NULLS FIRST",
        where: "((state = 2) AND (verification_state = 0))"
    end
  end
end
