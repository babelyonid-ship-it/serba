# frozen_string_literal: true

module Mcp
  module Tools
    module WorkItems
      class SaveWorkItemSavedViewService < Base::GraphqlService
        container_arguments record: :filters

        # Stable, edition-independent subset of WorkItems::SortingKeys.all, matching list_work_items.
        SORT_VALUES = ListWorkItemsService::SORT_VALUES
        MAX_FILTER_VALUES = ListWorkItemsService::MAX_FILTER_VALUES

        # The display settings an agent can fill from a user's request. The model's JSON schema has
        # more keys, but those take status IDs or column keys that no MCP tool returns. Keys can be
        # added later in any release; removing one is a breaking change.
        DISPLAY_SETTINGS_PROPERTIES = {
          viewMode: {
            type: 'string',
            enum: %w[list board table],
            description: 'Layout the saved view opens in. board and table open only in namespaces where ' \
              'those views are available, so the view can fail to open elsewhere.'
          },
          hiddenMetadataKeys: {
            type: 'array',
            items: {
              type: 'string',
              enum: %w[
                aiSession assignee blocked blocking dates health labels milestone parent popularity
                weight comments iteration status
              ]
            },
            uniqueItems: true,
            description: 'Work item fields to hide in the view.'
          },
          showEmptyGroups: {
            type: 'boolean',
            description: 'Whether to show groups, such as board columns, that have no work items.'
          },
          groupSort: {
            type: 'string',
            enum: %w[asc desc],
            description: 'Order of groups, such as board columns: ascending or descending.'
          }
        }.freeze

        STRING_LIST = { type: 'array', items: { type: 'string' }, maxItems: MAX_FILTER_VALUES }.freeze

        FILTER_PROPERTIES = {
          state: { type: 'string', enum: %w[opened closed all] },
          search: { type: 'string', description: 'Free-text search in title and description.' },
          author_username: { type: 'string' },
          assignee_usernames: STRING_LIST.merge(description: 'A work item must match all of them.'),
          label_name: STRING_LIST.merge(description: 'A work item must have all of them.'),
          milestone_title: STRING_LIST.merge(description: 'Cannot be combined with milestone_wildcard_id.'),
          milestone_wildcard_id: { type: 'string', enum: %w[NONE ANY STARTED UPCOMING] },
          types: { type: 'array', items: { type: 'string', enum: ListWorkItemsService::TYPE_VALUES } },
          created_after: { type: 'string', description: 'ISO 8601 time.' },
          created_before: { type: 'string', description: 'ISO 8601 time.' },
          updated_after: { type: 'string', description: 'ISO 8601 time.' },
          updated_before: { type: 'string', description: 'ISO 8601 time.' },
          due_after: { type: 'string', description: 'ISO 8601 time.' },
          due_before: { type: 'string', description: 'ISO 8601 time.' },
          not: {
            type: 'object',
            description: 'Work items to exclude.',
            properties: {
              assignee_usernames: STRING_LIST,
              author_username: STRING_LIST.merge(description: 'A list here, unlike the top-level filter.'),
              label_name: STRING_LIST,
              milestone_title: STRING_LIST,
              types: { type: 'array', items: { type: 'string', enum: ListWorkItemsService::TYPE_VALUES } }
            }
          },
          or: {
            type: 'object',
            description: 'Work items that match at least one value. Uses plural keys, unlike the top level.',
            properties: {
              assignee_usernames: STRING_LIST,
              author_usernames: STRING_LIST,
              label_names: STRING_LIST
            }
          }
        }.freeze

        register_version VERSIONS[:v0_1_0], {
          toolset: :work_items,
          human_description: 'Create a work item saved view in a GitLab project or group.',
          description: <<~DESC.strip,
            Create a work item saved view in the project or group given by exactly one of url,
            project_id, or group_id. A saved view stores the filters, sort, and layout of the work
            items list. Returns the saved view with its numeric id: pass it to get_saved_view_work_items,
            and use shareUrl to link to the view. Creating a view also subscribes you to it. If you are
            already at the subscribed view limit for the namespace, the last view in your subscribed
            list there is unsubscribed to make room. The response includes filterWarnings for any
            filter that was not saved because its value matched nothing, such as an unknown label or
            username.
          DESC
          annotations: {
            title: 'Create work item saved view',
            readOnlyHint: false,
            destructiveHint: true,
            idempotentHint: false,
            openWorldHint: false
          },
          input_schema: {
            type: 'object',
            properties: {
              url: {
                type: 'string',
                description: 'GitLab URL for the project or group.'
              },
              group_id: {
                type: 'string',
                description: 'ID or path of the group.'
              },
              project_id: {
                type: 'string',
                description: 'ID or path of the project.'
              },
              name: {
                type: 'string',
                description: 'Name of the saved view.'
              },
              description: {
                type: 'string',
                description: 'Description of the saved view.'
              },
              filters: {
                type: 'object',
                description: 'Work item filters for the saved view. Other WorkItemSavedViewFilterInput ' \
                  'GraphQL arguments are accepted too, in snake_case or camelCase.',
                properties: FILTER_PROPERTIES
              },
              display_settings: {
                type: 'object',
                description: 'Display settings for the saved view, for example {"viewMode": "board"}.',
                properties: DISPLAY_SETTINGS_PROPERTIES,
                additionalProperties: false
              },
              sort: {
                type: 'string',
                enum: SORT_VALUES,
                description: 'Sort order for the work items in the saved view. Newest first (CREATED_DESC) unless set.'
              },
              is_private: {
                type: 'boolean',
                description: 'Whether only you can see the saved view. The saved view is private unless this is false.'
              }
            },
            required: ['name']
          }
        }

        # @note filters.full_path can name another project or group, and get_saved_view_work_items
        #   reads work items from it, so it is governed as well.
        override :governed_containers
        def governed_containers(arguments)
          also_governed_by(super, filters_full_path(arguments[:filters])) do |path|
            ::Routable.find_by_full_path(path.to_s)
          end
        end

        protected

        def graphql_tool_class
          Mcp::Tools::WorkItems::CreateSavedViewTool
        end

        def perform_v0_1_0(arguments)
          execute_graphql_tool(arguments)
        end

        override :perform_default
        def perform_default(arguments = {})
          perform_v0_1_0(arguments)
        end

        private

        def filters_full_path(filters)
          return unless filters.is_a?(Hash)

          filters.to_h.transform_keys { |key| key.to_s.camelize(:lower) }['fullPath'].presence
        end
      end
    end
  end
end

Mcp::Tools::WorkItems::SaveWorkItemSavedViewService.prepend_mod
