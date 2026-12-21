# frozen_string_literal: true

class AddIndexNamespaceSettingsOnLockedDuoFeatures < Gitlab::Database::Migration[2.4]
  disable_ddl_transaction!

  milestone '19.8'

  INDEX_NAME = 'index_namespace_settings_on_namespace_id_lock_duo_features'

  def up
    add_concurrent_index :namespace_settings, :namespace_id, where: 'lock_duo_features_enabled', name: INDEX_NAME
  end

  # @note Reversibility is covered by the db:rollback CI job, which rolls back every migration after InitSchema.
  def down
    remove_concurrent_index_by_name :namespace_settings, INDEX_NAME
  end
end
