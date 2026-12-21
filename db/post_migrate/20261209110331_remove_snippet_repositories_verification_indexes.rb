# frozen_string_literal: true

class RemoveSnippetRepositoriesVerificationIndexes < Gitlab::Database::Migration[2.4]
  disable_ddl_transaction!

  milestone '19.8'

  STATE_INDEX = 'index_snippet_repositories_verification_state'
  NEEDS_INDEX = 'index_snippet_repositories_needs_verification'
  PENDING_INDEX = 'index_snippet_repositories_pending_verification'
  FAILED_INDEX = 'index_snippet_repositories_failed_verification'

  def up
    remove_concurrent_index_by_name :snippet_repositories, STATE_INDEX
    remove_concurrent_index_by_name :snippet_repositories, NEEDS_INDEX
    remove_concurrent_index_by_name :snippet_repositories, PENDING_INDEX
    remove_concurrent_index_by_name :snippet_repositories, FAILED_INDEX
  end

  def down
    # Tested by running db:migrate:down and db:migrate:up locally on the main, ci and sec databases.
    add_concurrent_index :snippet_repositories, :verification_state, name: STATE_INDEX

    add_concurrent_index :snippet_repositories, :verification_state,
      where: 'verification_state = 0 OR verification_state = 3', name: NEEDS_INDEX

    add_concurrent_index :snippet_repositories, :verified_at,
      order: { verified_at: 'ASC NULLS FIRST' }, where: 'verification_state = 0', name: PENDING_INDEX

    add_concurrent_index :snippet_repositories, :verification_retry_at,
      order: { verification_retry_at: 'ASC NULLS FIRST' }, where: 'verification_state = 3', name: FAILED_INDEX
  end
end
