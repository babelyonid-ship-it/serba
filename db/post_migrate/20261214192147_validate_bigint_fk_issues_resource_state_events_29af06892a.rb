# frozen_string_literal: true

class ValidateBigintFkIssuesResourceStateEvents29af06892a < Gitlab::Database::Migration[2.4]
  include Gitlab::Database::MigrationHelpers::ConvertToBigint

  disable_ddl_transaction!
  milestone '19.7'

  TABLE_NAME = 'issues'
  INT_COLUMN = 'id'
  SOURCE_TABLE = :resource_state_events
  SOURCE_COLUMN = :issue_id
  FK_NAME = :fk_rails_29af06892a_tmp

  def up
    return if skip_bigint_migration?(TABLE_NAME, [INT_COLUMN])

    # Added NOT VALID in 20261029110758 and already validated asynchronously on
    # GitLab.com, so this is a no-op there. Other installations validate here,
    # which took 9.2 minutes on a GitLab.com clone.
    validate_foreign_key(SOURCE_TABLE, SOURCE_COLUMN, name: FK_NAME)
  end

  def down
    # no-op: validating a foreign key needs no rollback
  end
end
