# frozen_string_literal: true

class DropExcludedMergeRequests < Gitlab::Database::Migration[2.4]
  disable_ddl_transaction!
  milestone '19.7'

  TABLE_NAME = :excluded_merge_requests
  INDEX_NAME = :index_excluded_merge_requests_on_merge_request_id

  def up
    drop_table TABLE_NAME, if_exists: true
  end

  # @note The table is recreated empty: its rows only drove the finalized diff commits backfills.
  #   The foreign key is restored by the down of the migration that removed it.
  #   Reversibility: tested by rolling back this migration, then 20261208134217; db/structure.sql matched master.
  def down
    create_table TABLE_NAME, if_not_exists: true do |t|
      t.bigint :merge_request_id, null: false
    end

    add_concurrent_index TABLE_NAME, :merge_request_id, name: INDEX_NAME
  end
end
