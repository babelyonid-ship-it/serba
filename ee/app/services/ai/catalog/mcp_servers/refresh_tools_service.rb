# frozen_string_literal: true

module Ai
  module Catalog
    module McpServers
      class RefreshToolsService
        include ::Gitlab::Loggable

        MAX_TOOLS = 500

        def initialize(mcp_server:, namespace:, headers: {})
          @mcp_server = mcp_server
          @namespace = namespace
          @headers = headers
        end

        def execute
          return error('Resource is unavailable') unless allowed?

          tools = served_tools
          return error("MCP server serves more than #{MAX_TOOLS} tools") if tools.size > MAX_TOOLS

          replace_tools(tools)

          ServiceResponse.success(payload: { tool_names: tools.keys })
        rescue ToolsClient::Error, ::Gitlab::HTTP::SilentModeBlockedError, *::Gitlab::HTTP::HTTP_ERRORS => e
          error(e.message)
        end

        private

        attr_reader :mcp_server, :namespace, :headers

        def allowed?
          Feature.enabled?(:governed_external_mcp_servers, namespace) &&
            ExternalMcpServerTool.namespace_can_hold_tools?(namespace, mcp_server)
        end

        def served_tools
          ToolsClient.new(url: mcp_server.url, headers: headers).list_tools
            .select { |tool| tool.is_a?(Hash) && ExternalMcpServerTool.valid_name?(tool['name']) }
            .uniq { |tool| tool['name'] }
            .sort_by { |tool| tool['name'] }
            .to_h { |tool| [tool['name'], description_of(tool)] }
        end

        def description_of(tool)
          ExternalMcpServerTool.clean_description(tool['description'])
        end

        def replace_tools(tools)
          ExternalMcpServerTool.transaction do
            ExternalMcpServerTool.for_server(namespace, mcp_server).without_names(tools.keys).delete_all
            upsert_tools(tools) if tools.any?
          end
        end

        def upsert_tools(tools)
          rows = tools.map do |name, description|
            {
              namespace_id: namespace.id,
              ai_catalog_mcp_server_id: mcp_server.id,
              name: name,
              description: description
            }
          end

          ExternalMcpServerTool.upsert_all(
            rows,
            unique_by: [:namespace_id, :ai_catalog_mcp_server_id, :name],
            update_only: [:description]
          )
        end

        def error(message)
          ::Gitlab::AppJsonLogger.warn(
            build_structured_payload_labkit(
              Labkit::Fields::LOG_MESSAGE => 'Failed to refresh the tools of an MCP server',
              Labkit::Fields::GL_NAMESPACE_ID => namespace.id,
              Labkit::Fields::ERROR_MESSAGE => message,
              mcp_server_id: mcp_server.id
            )
          )

          ServiceResponse.error(message: message)
        end
      end
    end
  end
end
