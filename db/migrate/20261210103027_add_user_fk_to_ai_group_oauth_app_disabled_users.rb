# frozen_string_literal: true

class AddUserFkToAiGroupOauthAppDisabledUsers < Gitlab::Database::Migration[2.4]
  disable_ddl_transaction!
  milestone '19.8'

  def up
    add_concurrent_foreign_key :ai_group_oauth_app_disabled_users, :users, # rubocop:disable Migration/ForeignKeysToDestroyServiceTables -- Users::DestroyService declares handles_removal_of by: :dependent
      column: :user_id, on_delete: :cascade
  end

  def down
    with_lock_retries do
      remove_foreign_key_if_exists :ai_group_oauth_app_disabled_users, :users, column: :user_id
    end
  end
end
