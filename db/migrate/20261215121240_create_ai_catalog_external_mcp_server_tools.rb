# frozen_string_literal: true

class CreateAiCatalogExternalMcpServerTools < Gitlab::Database::Migration[2.4]
  milestone '19.8'

  def change
    create_table :ai_catalog_external_mcp_server_tools do |t|
      t.timestamps_with_timezone null: false
      t.bigint :namespace_id, null: false
      t.bigint :ai_catalog_mcp_server_id, null: false
      t.text :name, null: false, limit: 255
      t.text :description, limit: 2048

      t.index [:namespace_id, :ai_catalog_mcp_server_id, :name], unique: true,
        name: 'idx_ai_catalog_ext_mcp_server_tools_on_ns_server_and_name'
      t.index :ai_catalog_mcp_server_id, name: 'idx_ai_catalog_ext_mcp_server_tools_on_server_id'
    end
  end
end
