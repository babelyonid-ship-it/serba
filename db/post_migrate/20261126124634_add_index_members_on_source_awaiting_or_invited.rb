# frozen_string_literal: true

class AddIndexMembersOnSourceAwaitingOrInvited < Gitlab::Database::Migration[2.4]
  disable_ddl_transaction!

  milestone '19.7'

  INDEX_NAME = 'index_members_on_source_awaiting_or_invited'

  def up
    # state 1 is Member::STATE_AWAITING (members waiting for approval, for example over the user cap)
    add_concurrent_index :members, [:source_id, :source_type],
      where: 'state = 1 OR invite_token IS NOT NULL',
      name: INDEX_NAME
  end

  def down
    remove_concurrent_index_by_name :members, INDEX_NAME
  end
end
