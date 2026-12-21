# frozen_string_literal: true

class CreateAiGroupAllowedOauthApplications < Gitlab::Database::Migration[2.4]
  milestone '19.8'

  def change
    create_table :ai_group_allowed_oauth_applications do |t|
      # The unique indexes below lead with group_id, so they also serve the foreign key.
      t.references :group, null: false, index: false
      t.references :oauth_application, null: true,
        index: { name: 'idx_ai_group_allowed_oauth_apps_on_oauth_application_id' }
      t.timestamps_with_timezone null: false
      t.text :cimd_url, limit: 2048

      t.index [:group_id, :oauth_application_id],
        unique: true,
        name: 'idx_ai_group_allowed_oauth_apps_on_group_id_and_app_id'
      t.index [:group_id, :cimd_url],
        unique: true,
        name: 'idx_ai_group_allowed_oauth_apps_on_group_id_and_cimd_url'

      t.check_constraint 'num_nonnulls(oauth_application_id, cimd_url) = 1',
        name: 'check_ai_group_allowed_oauth_apps_one_match_key'
      # limit: 2048 counts characters; the unique index on cimd_url needs a byte limit.
      t.check_constraint 'octet_length(cimd_url) <= 2048',
        name: 'check_ai_group_allowed_oauth_apps_cimd_url_bytes'
    end
  end
end
