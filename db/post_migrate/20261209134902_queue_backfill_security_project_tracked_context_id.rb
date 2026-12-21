# frozen_string_literal: true

# rubocop:disable BackgroundMigration/DictionaryFile -- MarkDuplicateDefaultTrackedContextsAsNonDefault is finished on
# GitLab.com only. Self-managed instances get this backfill after that migration is finalized, see
# https://gitlab.com/gitlab-org/gitlab/-/work_items/640290
class QueueBackfillSecurityProjectTrackedContextId < Gitlab::Database::Migration[2.4]
  milestone '19.8'

  restrict_gitlab_migration gitlab_schema: :gitlab_sec

  disable_ddl_transaction!

  MIGRATION = "BackfillSecurityProjectTrackedContextId"
  DELAY_INTERVAL = 2.minutes
  BATCH_SIZE = 10_000
  SUB_BATCH_SIZE = 200

  def up
    return unless Gitlab.com_except_jh?

    # The backfill relies on each project having at most one default tracked context.
    ensure_batched_background_migration_is_finished(
      job_class_name: 'MarkDuplicateDefaultTrackedContextsAsNonDefault',
      table_name: :security_project_tracked_contexts,
      column_name: :id,
      job_arguments: [],
      # Queued in 19.6, after the last required stop. Safe because this only runs on GitLab.com.
      skip_early_finalization_validation: true
    )

    queue_batched_background_migration(
      MIGRATION,
      :vulnerability_occurrences,
      :id,
      job_interval: DELAY_INTERVAL,
      batch_size: BATCH_SIZE,
      sub_batch_size: SUB_BATCH_SIZE
    )
  end

  def down
    return unless Gitlab.com_except_jh?

    delete_batched_background_migration(MIGRATION, :vulnerability_occurrences, :id, [])
  end
end
# rubocop:enable BackgroundMigration/DictionaryFile
