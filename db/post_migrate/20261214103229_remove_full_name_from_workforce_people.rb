# frozen_string_literal: true

class RemoveFullNameFromWorkforcePeople < Gitlab::Database::Migration[2.4]
  disable_ddl_transaction!
  milestone '19.8'

  def up
    with_lock_retries do
      remove_column :workforce_people, :full_name, if_exists: true
    end
  end

  def down
    with_lock_retries do
      add_column :workforce_people, :full_name, :text, if_not_exists: true
    end

    add_text_limit :workforce_people, :full_name, 255
  end
end
