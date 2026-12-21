# frozen_string_literal: true

class ValidateBigintFkIssuesIssueSearchDataIssueSearchDataIssueIdFkey < Gitlab::Database::Migration[2.4]
  include Gitlab::Database::MigrationHelpers::ConvertToBigint
  include Gitlab::Database::PartitioningMigrationHelpers

  disable_ddl_transaction!
  milestone '19.7'

  TABLE_NAME = 'issues'
  INT_COLUMN = 'id'
  BIGINT_COLUMN = :id_convert_to_bigint
  SOURCE_TABLE = :issue_search_data
  SOURCE_COLUMN = :issue_id
  FK_NAME = :issue_search_data_issue_id_fkey_tmp

  def up
    return if skip_bigint_migration?(TABLE_NAME, [INT_COLUMN])

    # 20261029110658 added the foreign key to every partition but not to the parent,
    # which is what makes new partitions inherit it. validate: true validates the
    # partitions, a no-op on GitLab.com, and then adds it to the parent.

    # rubocop:disable Migration/ForeignKeysToDestroyServiceTables -- duplicates the existing
    # issue_search_data_issue_id_fkey on the bigint shadow column, so it introduces no new dependent records
    add_concurrent_partitioned_foreign_key(
      SOURCE_TABLE,
      TABLE_NAME,
      column: SOURCE_COLUMN,
      target_column: BIGINT_COLUMN,
      name: FK_NAME,
      on_delete: :cascade,
      validate: true,
      reverse_lock_order: true
    )
    # rubocop:enable Migration/ForeignKeysToDestroyServiceTables
  end

  def down
    # no-op: 20261029110658 owns the foreign key on the partitions, and removing it here
    # would undo that migration rather than this one
  end
end
