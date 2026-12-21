# frozen_string_literal: true

class AddIndexOnOauthOpenidRequestsResourceOwnerId < Gitlab::Database::Migration[2.4]
  disable_ddl_transaction!
  milestone '19.8'

  INDEX_NAME = 'index_oauth_openid_requests_on_resource_owner_id'

  def up
    add_concurrent_index :oauth_openid_requests, :resource_owner_id, name: INDEX_NAME
  end

  def down
    remove_concurrent_index_by_name :oauth_openid_requests, INDEX_NAME
  end
end
