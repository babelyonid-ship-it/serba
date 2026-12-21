# frozen_string_literal: true

class ValidateBigintFkIssuesTimelogsTimelogsIssuesIssueId < Gitlab::Database::Migration[2.4]
  include Gitlab::Database::MigrationHelpers::ConvertToBigint

  disable_ddl_transaction!
  milestone '19.7'

  TABLE_NAME = 'issues'
  INT_COLUMN = 'id'
  SOURCE_TABLE = :timelogs
  SOURCE_COLUMN = :issue_id
  FK_NAME = :fk_timelogs_issues_issue_id_tmp

  def up
    return if skip_bigint_migration?(TABLE_NAME, [INT_COLUMN])

    # Added NOT VALID in 20261029110810 and already validated asynchronously on
    # GitLab.com, so this is a no-op there. Other installations validate here,
    # which took 7.3 minutes on a GitLab.com clone.
    validate_foreign_key(SOURCE_TABLE, SOURCE_COLUMN, name: FK_NAME)
  end

  def down
    # no-op: validating a foreign key needs no rollback
  end
end
