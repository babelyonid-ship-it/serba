# frozen_string_literal: true

class CreateAiModelInstanceBoundariesTable < Gitlab::Database::Migration[2.4]
  milestone '19.7'

  TABLE_NAME = :ai_model_instance_boundaries
  INDEX_ON_ORGANIZATION_ID = 'index_ai_model_instance_boundaries_on_organization_id'
  BLOCKED_MODELS_CONSTRAINT = 'check_ai_model_instance_boundaries_blocked_models_is_array'
  EXCLUDED_COUNTRIES_SIZE_CONSTRAINT = 'check_ai_model_instance_boundaries_excluded_countries_size'
  BLOCKED_FAMILIES_SIZE_CONSTRAINT = 'check_ai_model_instance_boundaries_blocked_families_size'
  BLOCKED_PROVIDERS_SIZE_CONSTRAINT = 'check_ai_model_instance_boundaries_blocked_providers_size'
  BLOCKED_MODELS_SIZE_CONSTRAINT = 'check_ai_model_instance_boundaries_blocked_models_size'
  # Ai::ModelBoundaryLists::MAX_LIST_ENTRIES and the 64 KiB size limit on blocked_models.
  MAX_LIST_ENTRIES = 100
  MAX_BLOCKED_MODELS_BYTES = 64.kilobytes

  def up
    create_table TABLE_NAME, if_not_exists: true do |t|
      t.bigint :organization_id, null: false
      t.timestamps_with_timezone null: false
      t.integer :policy_version, null: false, default: 0
      t.text :excluded_developer_countries, array: true, null: false, default: []
      t.text :blocked_families, array: true, null: false, default: []
      t.text :blocked_providers, array: true, null: false, default: []
      t.jsonb :blocked_models, null: false, default: []

      t.index :organization_id, unique: true, name: INDEX_ON_ORGANIZATION_ID
      t.check_constraint "jsonb_typeof(blocked_models) = 'array'", name: BLOCKED_MODELS_CONSTRAINT
      t.check_constraint "cardinality(excluded_developer_countries) <= #{MAX_LIST_ENTRIES}",
        name: EXCLUDED_COUNTRIES_SIZE_CONSTRAINT
      t.check_constraint "cardinality(blocked_families) <= #{MAX_LIST_ENTRIES}",
        name: BLOCKED_FAMILIES_SIZE_CONSTRAINT
      t.check_constraint "cardinality(blocked_providers) <= #{MAX_LIST_ENTRIES}",
        name: BLOCKED_PROVIDERS_SIZE_CONSTRAINT
      t.check_constraint "octet_length(blocked_models::text) <= #{MAX_BLOCKED_MODELS_BYTES}",
        name: BLOCKED_MODELS_SIZE_CONSTRAINT
    end
    # The foreign key to organizations is added in a later migration, per the migration style guide.
  end

  # @note Reversibility tested with scripts/validate_migration_schema: rolled back and forward cleanly.
  def down
    drop_table TABLE_NAME, if_exists: true
  end
end
