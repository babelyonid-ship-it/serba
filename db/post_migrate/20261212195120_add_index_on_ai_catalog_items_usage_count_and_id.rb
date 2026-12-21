# frozen_string_literal: true

class AddIndexOnAiCatalogItemsUsageCountAndId < Gitlab::Database::Migration[2.4]
  milestone '19.8'

  disable_ddl_transaction!

  INDEX_NAME = 'i_ai_catalog_items_on_usage_count_and_id_not_deleted'

  def up
    add_concurrent_index :ai_catalog_items, [:last_30_day_usage_count, :id], where: 'deleted_at IS NULL',
      name: INDEX_NAME
  end

  # @note Verified up, down, and up on an isolated PostgreSQL 18 database.
  def down
    remove_concurrent_index_by_name :ai_catalog_items, INDEX_NAME
  end
end
