# frozen_string_literal: true

class AddPassesWithRejectedRowsToEncryptionKeyRotationTables < Gitlab::Database::Migration[2.4]
  milestone '19.7'

  def change
    add_column :encryption_key_rotation_tables, :passes_with_rejected_rows, :smallint, array: true, null: false,
      default: []
  end
end
