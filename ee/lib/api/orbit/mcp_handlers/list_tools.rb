# frozen_string_literal: true

module API
  module Orbit
    module McpHandlers
      class ListTools < Base
        def invoke
          tools = catalog_tools + direct_tools + wrapper_tools

          { tools: tools }
        end

        private

        def catalog_tools
          commands = ::Mcp::Tools::Orbit::CommandCatalog.commands(current_user)
          excluded = ToolCatalog::COMMAND_TOOL_NAMES + ToolCatalog::DIRECT_TOOL_NAMES
          commands = commands.reject { |command| excluded.include?(command[:name]) }
          commands.map do |command|
            ::Mcp::Tools::Orbit::CommandTool.new(command: command, context: nil).to_h.merge(trusted: true)
          end
        rescue ::Analytics::KnowledgeGraph::GrpcClient::ConnectionError,
          ::Analytics::KnowledgeGraph::GrpcClient::AuthorizationError => e
          log_error('catalog', e)
          []
        end

        def direct_tools
          return [] unless ToolCatalog.direct_tools_enabled?(current_user)

          ToolCatalog.direct_tools.map do |tool_class|
            tool_class.new(context: nil).to_h.merge(trusted: true)
          end
        end

        def wrapper_tools
          tools = grpc_client.list_tools
          tools.select { |tool| ToolCatalog::COMMAND_TOOL_NAMES.include?(tool[:name]) }.map do |tool|
            {
              name: tool[:name],
              description: tool[:description],
              inputSchema: tool[:parameters],
              trusted: ToolCatalog.trusted_tool?(tool[:name])
            }
          end
        rescue ::Analytics::KnowledgeGraph::GrpcClient::ConnectionError => e
          log_error('wrapper', e)
          []
        end

        def log_error(source, error)
          ::Gitlab::KnowledgeGraph::Logger.build.error(
            message: "list_tools #{source} error", error: error.message
          )
        end
      end
    end
  end
end
