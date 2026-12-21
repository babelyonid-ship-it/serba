# frozen_string_literal: true

Gitlab::Seeder.quiet do
  organization = Gitlab::DatabaseImporters::AdminOrganizationImporter.seeded_admin_organization
  admin = Gitlab::DatabaseImporters::AdminOrganizationImporter.seeded_admin
  group = Group.top_level.where(organization_id: organization.id).order(:id).first
  server_url = 'https://mcp.example.com/seeded-external-mcp-server'

  unless group
    puts "\nai_catalog_external_mcp_server_tools: skipped, the seeded organization has no top-level group"
    next
  end

  server_attributes = { organization_id: organization.id, url: server_url }

  server = Ai::Catalog::McpServer.where(server_attributes).order(:id).first

  if server
    puts "\nai_catalog_mcp_servers: seeded server already present"
  else
    server = Ai::Catalog::McpServer.create!(
      server_attributes.merge(
        created_by_id: admin&.id,
        name: 'Seeded external MCP server',
        transport: :http,
        auth_type: :no_auth
      )
    )
    puts "\nai_catalog_mcp_servers: created the seeded server"
  end

  tools = {
    'search' => 'Searches the issues of a project',
    'get_issue' => 'Reads one issue with its description and labels'
  }

  tool_rows = tools.map do |name, description|
    {
      namespace_id: group.id,
      ai_catalog_mcp_server_id: server.id,
      name: name,
      description: description,
      created_at: Time.current,
      updated_at: Time.current
    }
  end

  inserted = Ai::Catalog::ExternalMcpServerTool.insert_all(
    tool_rows, unique_by: [:namespace_id, :ai_catalog_mcp_server_id, :name]
  )
  puts "ai_catalog_external_mcp_server_tools: inserted #{inserted.length} rows for server #{server.id} " \
    "in group #{group.id}"
end
