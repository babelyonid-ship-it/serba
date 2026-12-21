# frozen_string_literal: true

FactoryBot.define do
  factory :ai_catalog_external_mcp_server_tool, class: 'Ai::Catalog::ExternalMcpServerTool' do
    mcp_server { association(:ai_catalog_mcp_server) }
    namespace { association(:group, organization: mcp_server.organization) }
    sequence(:name) { |n| "tool_#{n}" }
    description { 'Searches the issues of a project' }
  end
end
