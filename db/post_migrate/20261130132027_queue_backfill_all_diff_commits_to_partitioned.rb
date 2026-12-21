# frozen_string_literal: true

class QueueBackfillAllDiffCommitsToPartitioned < Gitlab::Database::Migration[2.4]
  milestone '19.7'

  restrict_gitlab_migration gitlab_schema: :gitlab_main_org

  MIGRATION = 'BackfillAllDiffCommitsToPartitioned'

  # Pre-swap names, true only where SwapMergeRequestDiffCommitsTable has not run, hence not on GitLab.com.
  SOURCE_TABLE = :merge_request_diff_commits
  TARGET_TABLE = 'merge_request_diff_commits_b5377a7a34'

  DELAY_INTERVAL = 2.minutes
  BATCH_SIZE = 500_000
  # Rows that need new metadata cost up to about 0.8 ms each on a cold cache, so 1,000 keeps a sub-batch under 1s.
  SUB_BATCH_SIZE = 1_000
  # Most batches only find rows the sync trigger already copied, so the optimizer would keep growing them.
  MAX_BATCH_SIZE = 1_500_000

  def up
    return if Gitlab.com_except_jh?

    # Rows written after this point carry project_id and a metadata pointer, so the forward sync trigger copies them.
    queue_batched_background_migration(
      MIGRATION,
      SOURCE_TABLE,
      :merge_request_diff_id,
      TARGET_TABLE,
      job_interval: DELAY_INTERVAL,
      batch_size: BATCH_SIZE,
      sub_batch_size: SUB_BATCH_SIZE,
      max_batch_size: MAX_BATCH_SIZE,
      min_cursor: [0, 0],
      max_cursor: max_cursor_from_table
    )
  end

  def down
    return if Gitlab.com_except_jh?

    delete_batched_background_migration(MIGRATION, SOURCE_TABLE, :merge_request_diff_id, [TARGET_TABLE])
  end

  private

  def max_cursor_from_table
    max_diff_id, max_order = define_batchable_model(SOURCE_TABLE)
                               .order(merge_request_diff_id: :desc, relative_order: :desc)
                               .pick(:merge_request_diff_id, :relative_order)

    [max_diff_id || 0, max_order || 0]
  end
end
