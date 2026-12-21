# frozen_string_literal: true

module API
  module Orbit
    module McpHandlers
      module ToolCatalog
        COMMAND_TOOL_NAMES = %w[list_commands invoke_command].freeze
        DIRECT_TOOL_NAMES = %w[get_orbit_context].freeze

        def self.trusted_tool?(name)
          COMMAND_TOOL_NAMES.include?(name) || DIRECT_TOOL_NAMES.include?(name)
        end

        def self.direct_tools_enabled?(user)
          ::Feature.enabled?(:orbit_mcp_direct_tools, user)
        end

        def self.direct_tools
          [::Mcp::Tools::Orbit::ContextTool]
        end

        def self.direct_tool(name)
          return unless DIRECT_TOOL_NAMES.include?(name)

          direct_tools.find { |tool_class| tool_class::TOOL_NAME == name }
        end
      end
    end
  end
end
