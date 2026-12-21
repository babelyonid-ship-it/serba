# frozen_string_literal: true

class RemoveTerraformStateVersionsVerificationIndexes < Gitlab::Database::Migration[2.4]
  disable_ddl_transaction!

  milestone '19.8'

  STATE_INDEX = 'index_terraform_state_versions_on_verification_state'
  NEEDS_INDEX = 'index_terraform_state_versions_needs_verification'
  PENDING_INDEX = 'index_terraform_state_versions_pending_verification'
  FAILED_INDEX = 'index_terraform_state_versions_failed_verification'

  def up
    remove_concurrent_index_by_name :terraform_state_versions, STATE_INDEX
    remove_concurrent_index_by_name :terraform_state_versions, NEEDS_INDEX
    remove_concurrent_index_by_name :terraform_state_versions, PENDING_INDEX
    remove_concurrent_index_by_name :terraform_state_versions, FAILED_INDEX
  end

  def down
    # Tested by running db:migrate:down and db:migrate:up locally on the main, ci and sec databases.
    add_concurrent_index :terraform_state_versions, :verification_state, name: STATE_INDEX

    add_concurrent_index :terraform_state_versions, :verification_state,
      where: 'verification_state = 0 OR verification_state = 3', name: NEEDS_INDEX

    add_concurrent_index :terraform_state_versions, :verified_at,
      order: { verified_at: 'ASC NULLS FIRST' }, where: 'verification_state = 0', name: PENDING_INDEX

    add_concurrent_index :terraform_state_versions, :verification_retry_at,
      order: { verification_retry_at: 'ASC NULLS FIRST' }, where: 'verification_state = 3', name: FAILED_INDEX
  end
end
