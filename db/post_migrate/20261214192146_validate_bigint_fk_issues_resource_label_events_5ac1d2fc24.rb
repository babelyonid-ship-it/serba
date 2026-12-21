# frozen_string_literal: true

class ValidateBigintFkIssuesResourceLabelEvents5ac1d2fc24 < Gitlab::Database::Migration[2.4]
  include Gitlab::Database::MigrationHelpers::ConvertToBigint

  disable_ddl_transaction!
  milestone '19.7'

  TABLE_NAME = 'issues'
  INT_COLUMN = 'id'
  SOURCE_TABLE = :resource_label_events
  SOURCE_COLUMN = :issue_id
  FK_NAME = :fk_rails_5ac1d2fc24_tmp

  def up
    return if skip_bigint_migration?(TABLE_NAME, [INT_COLUMN])

    # Added NOT VALID in 20261029110744 and already validated asynchronously on
    # GitLab.com, so this is a no-op there. Other installations validate here,
    # which took 29.8 minutes on a GitLab.com clone.
    validate_foreign_key(SOURCE_TABLE, SOURCE_COLUMN, name: FK_NAME)
  end

  def down
    # no-op: validating a foreign key needs no rollback
  end
end
