# frozen_string_literal: true

class QueueBackfillMlCandidateLatestMetrics < Gitlab::Database::Migration[2.4]
  milestone '19.8'

  restrict_gitlab_migration gitlab_schema: :gitlab_main_org

  MIGRATION = "BackfillMlCandidateLatestMetrics"
  BATCH_SIZE = 1_000
  SUB_BATCH_SIZE = 5

  def up
    queue_batched_background_migration(
      MIGRATION,
      :ml_candidates,
      :id,
      batch_size: BATCH_SIZE,
      sub_batch_size: SUB_BATCH_SIZE
    )
  end

  def down
    delete_batched_background_migration(MIGRATION, :ml_candidates, :id, [])
  end
end
