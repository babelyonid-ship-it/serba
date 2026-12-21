# frozen_string_literal: true

class QueueBackfillOauthOpenidRequestsResourceOwnerId < Gitlab::Database::Migration[2.4]
  milestone '19.8'
  restrict_gitlab_migration gitlab_schema: :gitlab_main_org

  MIGRATION = "BackfillOauthOpenidRequestsResourceOwnerId"
  DELAY_INTERVAL = 2.minutes
  BATCH_SIZE = 1000
  SUB_BATCH_SIZE = 100

  def up
    queue_batched_background_migration(
      MIGRATION,
      :oauth_openid_requests,
      :id,
      :resource_owner_id,
      :oauth_access_grants,
      :resource_owner_id,
      :access_grant_id,
      job_interval: DELAY_INTERVAL,
      batch_size: BATCH_SIZE,
      sub_batch_size: SUB_BATCH_SIZE
    )
  end

  def down
    delete_batched_background_migration(
      MIGRATION,
      :oauth_openid_requests,
      :id,
      [
        :resource_owner_id,
        :oauth_access_grants,
        :resource_owner_id,
        :access_grant_id
      ]
    )
  end
end
