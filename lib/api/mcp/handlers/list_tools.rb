# frozen_string_literal: true

module API
  module Mcp
    module Handlers
      # See: https://modelcontextprotocol.io/specification/2025-06-18/schema#listtoolsrequest
      class ListTools
        include ::Gitlab::InternalEventsTracking

        def initialize(manager, container: nil)
          @manager = manager
          @container = container
        end

        def invoke(current_user, options:, context: nil)
          read_only = options.read_only?
          tool_name_prefix = options.tool_name_prefix
          include_named_unlisted = options.include_named_unlisted?
          allowed_toolsets = options.allowed_toolsets
          selection_properties = toolset_selection_properties(options.toolset_selection, options.allowed_tools)
            .merge(read_only: read_only ? 'true' : 'false')

          @context = context
          tools_hash = manager.list_tools(context: context, toolsets: allowed_toolsets)

          allowed_tools = resolve_aliases(options.allowed_tools)
          warn_unknown_tools(allowed_tools, tools_hash)
          included = resolve_included(tools_hash, allowed_tools: allowed_tools, allowed_toolsets: allowed_toolsets)

          tools = tools_hash.filter_map do |name, tool|
            next nil if included && included.exclude?(name)
            next nil if read_only && !::Mcp::Tools::ReadOnly.permitted?(tool)
            next nil unless tool.available?(current_user)
            next nil if tool.unlisted? && !(include_named_unlisted && Array(allowed_tools).include?(name))

            tool_data = build_tool_data(name, tool, tool_name_prefix)

            governed_tool_data(tool_data, name, current_user)
          end

          track_internal_event('list_mcp_tools', user: current_user,
            additional_properties: selection_properties)
          logger.conditional_info(
            current_user,
            message: 'MCP tools list',
            event_name: 'tools_list',
            ai_component: 'mcp_server',
            tool_count: tools.size,
            **selection_properties
          )

          { tools: tools }
        end

        private

        def toolset_selection_properties(selection, allowed_tools)
          return {} if selection.nil?

          {
            toolset_source: selection[:source],
            requested_toolsets: selection[:names].join(',').presence,
            tools_header_present: allowed_tools.present?.to_s
          }.compact
        end

        def resolve_aliases(allowed_tools)
          return allowed_tools if allowed_tools.blank?

          allowed_tools.map { |name| manager.resolve_alias(name) }
        end

        def warn_unknown_tools(allowed_tools, tools_hash)
          return if allowed_tools.blank?

          known_names = tools_hash.keys.map(&:to_s)
          unknown = allowed_tools - known_names
          logger.warn(message: "Unknown MCP tool names in allowed_tools", names: unknown) if unknown.any?
        end

        def resolve_included(tools_hash, allowed_tools:, allowed_toolsets:)
          has_tools_filter = allowed_tools.present?
          has_toolset_filter = allowed_toolsets.present?
          return unless has_tools_filter || has_toolset_filter

          result = Set.new
          result.merge(allowed_tools) if has_tools_filter
          result.merge(manager.tools_in_toolsets(allowed_toolsets, tools: tools_hash)) if has_toolset_filter
          result
        end

        def build_tool_data(name, tool, tool_name_prefix)
          tool_data = {
            name: "#{tool_name_prefix}#{name}",
            description: tool.description,
            inputSchema: tool.input_schema
          }

          tool_data[:icons] = [tool.icons.first] if tool.try(:icons).present?

          annotations = tool.try(:annotations)
          tool_data[:annotations] = annotations if annotations.present?
          tool_data[:_meta] = {
            'com.gitlab/toolset' => tool.toolset.to_s,
            'com.gitlab/version' => tool.version
          }

          tool_data
        end

        def governed_tool_data(tool_data, _tool_name, _current_user)
          tool_data
        end

        def logger
          @logger ||= ::Gitlab::Mcp::Logger.build
        end

        attr_reader :manager, :context, :container
      end
    end
  end
end

API::Mcp::Handlers::ListTools.prepend_mod
