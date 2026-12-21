# frozen_string_literal: true

module Gitlab
  module BackgroundMigration
    class BackfillOauthOpenidRequestsResourceOwnerId < BackfillDesiredShardingKeyJob
      operation_name :backfill_oauth_openid_requests_resource_owner_id
      feature_category :system_access
    end
  end
end
