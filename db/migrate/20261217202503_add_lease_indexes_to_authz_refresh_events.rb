# frozen_string_literal: true

class AddLeaseIndexesToAuthzRefreshEvents < Gitlab::Database::Migration[2.4]
  include Gitlab::Database::PartitioningMigrationHelpers

  disable_ddl_transaction!
  milestone '19.8'

  TABLE_NAME = :authz_refresh_events
  LEASED_INDEX = 'index_authz_refresh_events_leased_first_attempts'
  SCOPE_INDEX = 'index_authz_refresh_events_pending_on_scope'
  UNSCOPED_INDEX = 'index_authz_refresh_events_pending_unscoped'
  UNSCOPED_QUEUED_INDEX = 'index_authz_refresh_events_pending_unscoped_queued'

  def up
    add_concurrent_partitioned_index(TABLE_NAME, :visible_at,
      where: 'status = 1 AND attempts = 0 AND visible_at IS NOT NULL', name: LEASED_INDEX)
    add_concurrent_partitioned_index(TABLE_NAME, [:target_type, :scope_id, :id],
      where: 'status = 1 AND scope_id IS NOT NULL', name: SCOPE_INDEX)
    add_concurrent_partitioned_index(TABLE_NAME, :id,
      where: 'status = 1 AND scope_id IS NULL', name: UNSCOPED_INDEX)
    add_concurrent_partitioned_index(TABLE_NAME, :first_queued_at,
      where: 'status = 1 AND scope_id IS NULL', name: UNSCOPED_QUEUED_INDEX)
  end

  def down
    remove_concurrent_partitioned_index_by_name(TABLE_NAME, UNSCOPED_QUEUED_INDEX)
    remove_concurrent_partitioned_index_by_name(TABLE_NAME, UNSCOPED_INDEX)
    remove_concurrent_partitioned_index_by_name(TABLE_NAME, SCOPE_INDEX)
    remove_concurrent_partitioned_index_by_name(TABLE_NAME, LEASED_INDEX)
  end
end
