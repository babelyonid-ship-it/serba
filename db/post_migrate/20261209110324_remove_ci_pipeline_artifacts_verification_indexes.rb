# frozen_string_literal: true

class RemoveCiPipelineArtifactsVerificationIndexes < Gitlab::Database::Migration[2.4]
  disable_ddl_transaction!

  milestone '19.8'

  STATE_INDEX = 'index_ci_pipeline_artifacts_verification_state'
  NEEDS_INDEX = 'index_ci_pipeline_artifacts_needs_verification'
  PENDING_INDEX = 'index_ci_pipeline_artifacts_pending_verification'
  FAILED_INDEX = 'index_ci_pipeline_artifacts_failed_verification'

  def up
    remove_concurrent_index_by_name :ci_pipeline_artifacts, STATE_INDEX
    remove_concurrent_index_by_name :ci_pipeline_artifacts, NEEDS_INDEX
    remove_concurrent_index_by_name :ci_pipeline_artifacts, PENDING_INDEX
    remove_concurrent_index_by_name :ci_pipeline_artifacts, FAILED_INDEX
  end

  def down
    # Tested by running db:migrate:down and db:migrate:up locally on the main, ci and sec databases.
    add_concurrent_index :ci_pipeline_artifacts, :verification_state, name: STATE_INDEX

    add_concurrent_index :ci_pipeline_artifacts, :verification_state,
      where: 'verification_state = 0 OR verification_state = 3', name: NEEDS_INDEX

    add_concurrent_index :ci_pipeline_artifacts, :verified_at,
      order: { verified_at: 'ASC NULLS FIRST' }, where: 'verification_state = 0', name: PENDING_INDEX

    add_concurrent_index :ci_pipeline_artifacts, :verification_retry_at,
      order: { verification_retry_at: 'ASC NULLS FIRST' }, where: 'verification_state = 3', name: FAILED_INDEX
  end
end
