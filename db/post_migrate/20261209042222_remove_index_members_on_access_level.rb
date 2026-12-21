# frozen_string_literal: true

class RemoveIndexMembersOnAccessLevel < Gitlab::Database::Migration[2.4]
  disable_ddl_transaction!

  milestone '19.7'

  INDEX_NAME = 'index_members_on_access_level'

  def up
    remove_concurrent_index_by_name :members, INDEX_NAME
  end

  def down
    add_concurrent_index :members, :access_level, name: INDEX_NAME
  end
end
