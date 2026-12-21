# frozen_string_literal: true

class CreateAiGroupOauthAppDisabledUsers < Gitlab::Database::Migration[2.4]
  milestone '19.8'

  def change
    create_table :ai_group_oauth_app_disabled_users do |t|
      # The unique index below leads with group_id, so it also serves the group foreign key.
      t.references :group, null: false, index: false
      t.references :user, null: false
      t.datetime_with_timezone :created_at, null: false

      t.index [:group_id, :user_id], unique: true, name: 'idx_ai_group_oauth_app_disabled_users_on_group_and_user'
    end
  end
end
