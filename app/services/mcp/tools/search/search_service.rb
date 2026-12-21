# frozen_string_literal: true

module Mcp
  module Tools
    module Search
      class SearchService < Base::AggregatedService
        include Gitlab::Utils::StrongMemoize
        include Mcp::Tools::Concerns::ResourceFinder
        extend ::Gitlab::Utils::Override

        LEVEL_LABELS = {
          global: 'instance-wide',
          group: 'group',
          project: 'project'
        }.freeze

        NARROWER_LEVEL_ARGUMENTS = {
          global: { group: 'group_id', project: 'project_id' },
          group: { project: 'project_id' },
          project: {}
        }.freeze

        # description and input_schema
        # rely upon the database and are defined
        # as methods for lazy loading
        register_version VERSIONS[:v0_1_0], {
          toolset: :core,
          human_description: 'Search across GitLab.',
          annotations: {
            title: 'Search GitLab',
            readOnlyHint: true,
            idempotentHint: true,
            openWorldHint: false
          }
        }

        override :tool_name
        def self.tool_name
          'search'
        end

        override :tool_aliases
        def self.tool_aliases
          ['gitlab_search']
        end

        override :description
        def description
          description_parts.join("\n")
        end

        override :input_schema
        def input_schema
          Mcp::Tools::Base::SchemaDefaults.with_additional_properties(
            type: 'object',
            properties: properties,
            required: %w[scope search]
          )
        end

        protected

        override :perform_default
        def perform_default(arguments = {})
          error = scope_error(arguments)
          return error if error

          super
        end

        private

        def scope_error(arguments)
          level = search_level(arguments).as_sym
          scope = arguments[:scope].to_s
          container = search_container(arguments, level)
          return if container == :unresolved

          valid_scopes = available_search_scopes(level, container)
          return if valid_scopes.include?(scope)

          message = "scope '#{scope}' is not available for #{LEVEL_LABELS[level]} search. " \
            "Valid scopes: #{valid_scopes.join(', ')}."
          hint = scope_hint(level, scope)
          message = "#{message} #{hint}" if hint

          Mcp::Tools::Base::Response.error(message, reason: Mcp::Tools::Base::Response::Reason::BAD_REQUEST)
        end

        def search_container(arguments, level)
          return if level == :global

          container, ability =
            if level == :project
              [find_project(arguments[:project_id].to_s), :read_project]
            else
              [find_group(arguments[:group_id].to_s), :read_group]
            end

          container && ::Ability.allowed?(current_user, ability, container) ? container : :unresolved
        end

        def scope_hint(level, scope)
          arguments = NARROWER_LEVEL_ARGUMENTS[level].filter_map do |narrower_level, argument|
            argument if available_search_scopes(narrower_level).include?(scope)
          end
          return if arguments.empty?

          "To use this scope, provide #{arguments.join(' or ')}."
        end

        def properties
          state_description = <<~DESC.strip
            Filter results by state. Available states:
            - Work items: #{Issue.available_states.keys.join(', ')}
            - Merge requests: #{MergeRequest.available_states.keys.join(', ')}

            Only applies to work_items and merge_requests scopes.
          DESC

          scopes = %i[global group project].index_with { |context| available_search_scopes(context) }

          scope_description = <<~DESC.strip
            Specify the type of content to search for. Available content types vary by search context:

            - GitLab instance: #{scopes[:global].join(', ')}
            - Group: #{scopes[:group].join(', ')}
            - Project: #{scopes[:project].join(', ')}

            Examples:
            - Use "work_items" to search for issues, tasks, epics, and other work items
            - Use "merge_requests" to search for merge requests
            - Use "blobs" to search code files
            - Use "notes" to search comments across different content
            - Use "commits" to search commit messages
          DESC

          order_by_description = <<~DESC.strip
            Specify how to order search results.
            - Allowed values: created_at only
            - When omitted:
              * Basic search: sorted by created_at descending
              * Advanced search: sorted by relevance
          DESC

          sort_description = <<~DESC.strip
            Specify the sort direction for results. Works with order_by parameter
            - Allowed values: asc, desc
          DESC

          properties_hash = {
            scope: {
              type: 'string',
              enum: scopes.values.flatten.uniq,
              description: scope_description
            },
            search: {
              type: 'string',
              description: 'The term to search for'
            },
            group_id: {
              type: 'string',
              description: 'Provide to search within a group. The ID or full path of the group'
            },
            project_id: {
              type: 'string',
              description: 'Provide to search within a project. The ID or full path of the project'
            },
            state: {
              type: 'string',
              description: state_description
            },
            confidential: {
              type: 'boolean',
              description: 'Filter results by confidentiality. Available for work_items scope; ' \
                'other scopes are ignored.'
            },
            order_by: {
              type: 'string',
              description: order_by_description
            },
            sort: {
              type: 'string',
              description: sort_description
            }
          }

          properties_hash.merge(input_schema_pagination_params)
        end

        def description_parts
          [
            'Search across GitLab with automatic selection of the best available search method.',
            'Requires `scope` and `search` (for example, `{"scope": "work_items", "search": "rate limit"}`).',
            'Set `scope` to the type of content to find (for example, `blobs` for code, `work_items`, ' \
              '`merge_requests`, `commits`, `notes`, `projects`); see the `scope` parameter for the ' \
              'scopes available at each level. Keyword search matches exact terms. To list work items by ' \
              'author, labels, or milestone without a search term, use list_work_items instead.',
            '',
            "**Capabilities:** #{search_capabilities.join(', ')}",
            '',
            '**Syntax Examples:**',
            "- Basic: \"bug fix\", \"filename:*.rb\", \"extension:js\""
          ]
        end

        def search_capabilities
          ['basic (keywords, file filters)']
        end

        override :select_tool
        def select_tool(args)
          tool_name = case search_level(args).as_sym
                      when :global
                        :gitlab_search_in_instance
                      when :group
                        :gitlab_search_in_group
                      when :project
                        :gitlab_search_in_project
                      else
                        raise ArgumentError, "Unsupported search level: #{search_level(args).as_sym}"
                      end

          tools.find { |tool| tool.name.to_sym == tool_name }
        end

        override :transform_arguments
        def transform_arguments(args)
          case search_level(args).as_sym
          when :group
            args.merge(id: args[:group_id])
          when :project
            args.merge(id: args[:project_id])
          else
            args
          end
        end

        def search_level(args)
          strong_memoize_with(:search_level, args) do
            ::Search::Level.new(args)
          end
        end

        def available_search_scopes(context, container = nil)
          ::Search::Scopes.available_for_context(context: context, container: container, include_api_only: false)
        end

        # overridden in EE
        def advanced_search_enabled?
          false
        end

        # overridden in EE
        def exact_code_search_enabled?
          false
        end
      end
    end
  end
end

Mcp::Tools::Search::SearchService.prepend_mod
