# frozen_string_literal: true

class AddOauthApplicationFkToAiGroupAllowedOauthApplications < Gitlab::Database::Migration[2.4]
  disable_ddl_transaction!
  milestone '19.8'

  def up
    add_concurrent_foreign_key :ai_group_allowed_oauth_applications, :oauth_applications, # rubocop:disable Migration/ForeignKeysToDestroyServiceTables -- cascade-only, listed in destroy_service_foreign_keys_todo.yml
      column: :oauth_application_id, on_delete: :cascade
  end

  def down
    with_lock_retries do
      remove_foreign_key_if_exists :ai_group_allowed_oauth_applications, column: :oauth_application_id
    end
  end
end
