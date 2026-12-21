# frozen_string_literal: true

class RemoveIndexTermAgreementsOnUserId < Gitlab::Database::Migration[2.4]
  disable_ddl_transaction!

  milestone '19.7'

  INDEX_NAME = 'index_term_agreements_on_user_id'

  def up
    remove_concurrent_index_by_name :term_agreements, INDEX_NAME
  end

  def down
    add_concurrent_index :term_agreements, :user_id, name: INDEX_NAME
  end
end
