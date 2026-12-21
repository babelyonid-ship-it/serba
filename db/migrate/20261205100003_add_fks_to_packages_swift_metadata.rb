# frozen_string_literal: true

class AddFksToPackagesSwiftMetadata < Gitlab::Database::Migration[2.4]
  disable_ddl_transaction!
  milestone '19.8'

  def up
    add_concurrent_foreign_key :packages_swift_metadata, :packages_packages,
      column: :package_id, on_delete: :cascade
    add_concurrent_foreign_key :packages_swift_metadata, :projects,
      column: :project_id, on_delete: :cascade
  end

  def down
    with_lock_retries do
      remove_foreign_key_if_exists :packages_swift_metadata, :projects, column: :project_id
    end

    with_lock_retries do
      remove_foreign_key_if_exists :packages_swift_metadata, :packages_packages, column: :package_id
    end
  end
end
