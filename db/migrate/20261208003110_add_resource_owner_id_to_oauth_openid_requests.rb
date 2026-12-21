# frozen_string_literal: true

class AddResourceOwnerIdToOauthOpenidRequests < Gitlab::Database::Migration[2.4]
  milestone '19.8'

  def change
    add_column :oauth_openid_requests, :resource_owner_id, :bigint
  end
end
