# frozen_string_literal: true

class AddAutoModeClassifierEnabledToNamespaceAiSettings < Gitlab::Database::Migration[2.4]
  milestone '19.8'

  def change
    add_column :namespace_ai_settings, :auto_mode_classifier_enabled, :boolean
  end
end
