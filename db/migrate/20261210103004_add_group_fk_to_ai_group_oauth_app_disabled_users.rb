# frozen_string_literal: true

class AddGroupFkToAiGroupOauthAppDisabledUsers < Gitlab::Database::Migration[2.4]
  disable_ddl_transaction!
  milestone '19.8'

  def up
    add_concurrent_foreign_key :ai_group_oauth_app_disabled_users, :namespaces,
      column: :group_id, on_delete: :cascade
  end

  def down
    with_lock_retries do
      remove_foreign_key_if_exists :ai_group_oauth_app_disabled_users, :namespaces, column: :group_id
    end
  end
end
