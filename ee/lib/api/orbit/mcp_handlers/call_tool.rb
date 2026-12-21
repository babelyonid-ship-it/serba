# frozen_string_literal: true

module API
  module Orbit
    module McpHandlers
      class CallTool < Base
        include ::Analytics::Orbit::CommandInterceptor

        def invoke
          tool_name = params[:name]
          arguments = params[:arguments] || {}

          raise ArgumentError, "Missing required parameter 'name'" if tool_name.blank?
          raise ArgumentError, "Arguments must be a Hash" unless arguments.is_a?(Hash)
          raise ArgumentError, "Unknown tool: #{tool_name}" unless known_tool?(tool_name)

          result = dispatch_tool(tool_name, arguments)

          return result if result.is_a?(OrbitQuery)
          return result if result.is_a?(Hash) && result.key?(:isError)

          format_success(result)
        rescue ::Analytics::KnowledgeGraph::GrpcClient::ConnectionError => e
          log_error('connection_error', e)
          raise ::API::Orbit::Mcp::InternalError, e.message unless e.client_error? && e.grpc_details.present?

          format_error(e.grpc_details)
        rescue ::Analytics::KnowledgeGraph::GrpcClient::AuthorizationError => e
          log_error('authorization_error', e)
          raise ::API::Orbit::Mcp::InternalError, e.message
        end

        private

        def dispatch_tool(tool_name, arguments)
          direct_tool = ToolCatalog.direct_tool(tool_name)
          return dispatch_direct_tool(direct_tool, arguments) if direct_tool

          case tool_name
          when 'list_commands'
            dispatch_list_commands(arguments)
          when 'invoke_command'
            dispatch_invoke_command(arguments)
          else
            dispatch_command(tool_name, arguments)
          end
        end

        def known_tool?(tool_name)
          return true if ToolCatalog::COMMAND_TOOL_NAMES.include?(tool_name)
          return ToolCatalog.direct_tools_enabled?(current_user) if ToolCatalog::DIRECT_TOOL_NAMES.include?(tool_name)

          ::Mcp::Tools::Orbit::CommandCatalog.commands(current_user).any? { |command| command[:name] == tool_name }
        end

        def dispatch_direct_tool(tool_class, arguments)
          tool_context = ::Mcp::Tools::RequestContext.new(
            current_user: current_user,
            access_token: access_token,
            request: request
          )
          tool = tool_class.new(context: tool_context)
          string_args = arguments.stringify_keys
          denial = enforce_direct_tool_governance(tool, tool_class::TOOL_NAME, string_args)
          return denial if denial

          tool.execute(
            request: request,
            params: { name: tool_class::TOOL_NAME, arguments: string_args }
          ).except(:reason)
        end

        def enforce_direct_tool_governance(tool, tool_name, arguments)
          return unless ::Ai::ToolRules::McpGovernance.enabled_anywhere?

          result = ::Ai::ToolRules::McpGovernance.check_denied(
            containers: tool.governed_containers(arguments.with_indifferent_access).containers,
            tool_name: tool_name,
            current_user: current_user,
            access_token: access_token
          )
          return unless result&.dig(:denied)

          error_class =
            if result[:refused]
              ::EE::API::Mcp::Handlers::CallTool::SessionRefusedError
            else
              ::API::Mcp::Handlers::CallTool::ToolDeniedError
            end

          ::Mcp::Tools::Base::Response.error(
            error_class.new(tool_name, result[:denied_by]).result_text
          ).except(:reason)
        end

        def dispatch_command(command_name, arguments)
          invoke_orbit_command(
            command_name, arguments,
            user: current_user, grpc_client: grpc_client, request_context: request_context,
            mcp_request_id: mcp_request_id
          )
        rescue ::Analytics::Orbit::CommandInterceptor::CommandError => e
          format_error(e.message)
        end

        def dispatch_list_commands(arguments)
          format = orbit_command_format(arguments)
          grpc_client.list_agent_commands(
            command_names: normalize_orbit_command_names(arguments['command_names'] || arguments[:command_names]),
            format: format
          )
        rescue ::Analytics::Orbit::CommandInterceptor::CommandError => e
          format_error(e.message)
        end

        def dispatch_invoke_command(arguments)
          dispatch_command(*parse_invoke_command_arguments(arguments))
        end

        def parse_invoke_command_arguments(arguments)
          args = arguments.stringify_keys
          unknown_keys = args.keys - %w[command_name parameters]
          unless unknown_keys.empty?
            raise ArgumentError,
              "Unknown top-level parameter(s) for invoke_command: #{unknown_keys.join(', ')}. " \
                "Put downstream command inputs inside 'parameters'."
          end

          command_name = args['command_name']
          raise ArgumentError, "Missing required parameter 'command_name'" if command_name.blank?

          parameters = args['parameters'] || {}
          raise ArgumentError, "'parameters' must be a Hash" unless parameters.is_a?(Hash)

          [command_name, parameters]
        end

        def format_success(result)
          ::Analytics::KnowledgeGraph::QueryRunner::McpRenderer.tool_result(orbit_command_text(result), is_error: false)
        end

        def format_error(message)
          ::Analytics::KnowledgeGraph::QueryRunner::McpRenderer.tool_result(message, is_error: true)
        end

        def log_error(type, error)
          ::Gitlab::KnowledgeGraph::Logger.build.error(
            message: "MCP Orbit call_tool #{type}",
            error: error.message,
            tool_name: params[:name]
          )
        end
      end
    end
  end
end
