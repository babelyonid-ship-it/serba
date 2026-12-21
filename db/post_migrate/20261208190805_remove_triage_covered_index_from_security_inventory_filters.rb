# frozen_string_literal: true

class RemoveTriageCoveredIndexFromSecurityInventoryFilters < Gitlab::Database::Migration[2.4]
  disable_ddl_transaction!
  milestone '19.7'

  TABLE_NAME = :security_inventory_filters
  OLD_INDEX_NAME = 'idx_sec_inv_filters_traversal_proj_triage_covered'

  def up
    remove_concurrent_index_by_name(TABLE_NAME, OLD_INDEX_NAME)
  end

  def down
    add_concurrent_index(
      TABLE_NAME,
      %i[traversal_ids project_id],
      name: OLD_INDEX_NAME,
      include: %i[triage_capabilities_on triage_capabilities_auto],
      where: 'NOT archived AND triage_capabilities_on <> 0'
    )
  end
end
