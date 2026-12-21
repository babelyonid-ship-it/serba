# frozen_string_literal: true

class AddProjectFkToAiModelBoundaries < Gitlab::Database::Migration[2.4]
  disable_ddl_transaction!

  milestone '19.7'

  def up
    add_concurrent_foreign_key :ai_model_boundaries, :projects, column: :project_id, on_delete: :cascade
  end

  # @note Reversibility tested with scripts/validate_migration_schema: rolled back and forward cleanly.
  def down
    with_lock_retries do
      remove_foreign_key_if_exists :ai_model_boundaries, column: :project_id
    end
  end
end
