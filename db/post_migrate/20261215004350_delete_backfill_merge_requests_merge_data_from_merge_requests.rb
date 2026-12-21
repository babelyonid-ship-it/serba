# frozen_string_literal: true

class DeleteBackfillMergeRequestsMergeDataFromMergeRequests < Gitlab::Database::Migration[2.4]
  restrict_gitlab_migration gitlab_schema: :gitlab_main_org
  milestone '19.8'

  MIGRATION = 'BackfillMergeRequestsMergeDataFromMergeRequests'

  def up
    delete_batched_background_migration(MIGRATION, :merge_requests, :id, [])
  end

  def down
    # no-op: the backfill is abandoned and must not be queued again
  end
end
