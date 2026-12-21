# frozen_string_literal: true

class AddIndexNamespaceSettingsOnPolicyStoreExperiment < Gitlab::Database::Migration[2.4]
  disable_ddl_transaction!

  milestone '19.8'

  INDEX_NAME = 'idx_namespace_settings_on_ns_id_where_policy_store_experiment'

  def up
    add_concurrent_index :namespace_settings, :namespace_id,
      where: 'policy_store_experiment_enabled = true', name: INDEX_NAME
  end

  def down
    remove_concurrent_index_by_name :namespace_settings, INDEX_NAME
  end
end
