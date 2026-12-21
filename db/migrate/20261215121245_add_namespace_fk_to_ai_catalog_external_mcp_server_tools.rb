# frozen_string_literal: true

class AddNamespaceFkToAiCatalogExternalMcpServerTools < Gitlab::Database::Migration[2.4]
  disable_ddl_transaction!

  milestone '19.8'

  def up
    add_concurrent_foreign_key :ai_catalog_external_mcp_server_tools, :namespaces,
      column: :namespace_id, on_delete: :cascade
  end

  def down
    with_lock_retries do
      remove_foreign_key_if_exists :ai_catalog_external_mcp_server_tools, column: :namespace_id
    end
  end
end
