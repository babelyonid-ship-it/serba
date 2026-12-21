# frozen_string_literal: true

class AddRestrictOauthApplicationsToNamespaceSettings < Gitlab::Database::Migration[2.4]
  milestone '19.8'

  def change
    add_column :namespace_settings, :restrict_oauth_applications, :boolean, default: false, null: false
  end
end
