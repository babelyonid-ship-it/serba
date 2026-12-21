# frozen_string_literal: true

class CreatePackagesSwiftMetadata < Gitlab::Database::Migration[2.4]
  milestone '19.8'

  UNIQUE_INDEX_NAME = 'index_packages_swift_metadata_on_project_identifier_version'
  ORDER_INDEX_NAME = 'index_packages_swift_metadata_on_project_identifier_package_id'

  def change
    create_table :packages_swift_metadata, id: false do |t|
      t.references :package, primary_key: true, default: nil, index: false
      t.references :project, null: false, index: false
      t.timestamps_with_timezone null: false
      t.text :identifier, null: false, limit: 255
      t.text :version, null: false, limit: 255

      t.index [:project_id, :identifier, :version], unique: true, name: UNIQUE_INDEX_NAME
      t.index [:project_id, :identifier, :package_id], name: ORDER_INDEX_NAME
    end
  end
end
