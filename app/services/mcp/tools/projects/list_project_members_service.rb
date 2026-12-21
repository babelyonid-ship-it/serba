# frozen_string_literal: true

module Mcp
  module Tools
    module Projects
      class ListProjectMembersService < Base::GraphqlService
        ACCESS_LEVELS = %w[guest planner reporter security_manager developer maintainer owner].freeze

        register_version VERSIONS[:v0_1_0], {
          toolset: :core,
          human_description: 'List the members of a GitLab project.',
          description: 'List the members of a GitLab project with their role and access level. ' \
            'Direct members only, unless include_inherited is true.',
          input_schema: {
            type: 'object',
            required: %w[project_id],
            properties: {
              project_id: {
                type: 'string',
                description: 'ID or full path of the project'
              },
              access_levels: {
                type: 'array',
                description: 'Return only members with one of these access levels.',
                items: {
                  type: 'string',
                  enum: ACCESS_LEVELS
                },
                maxItems: ACCESS_LEVELS.size
              },
              include_inherited: {
                type: 'boolean',
                description: 'Include members inherited from parent groups.'
              },
              query: {
                type: 'string',
                description: 'Filter by name or username.'
              },
              **Mcp::Tools::Concerns::CursorPagination.input_schema_params(items: 'members', cursor_style: :metadata)
            }
          },
          annotations: {
            title: 'List project members',
            readOnlyHint: true,
            idempotentHint: true,
            openWorldHint: false
          }
        }

        protected

        def graphql_tool_class
          Mcp::Tools::Projects::ListProjectMembersTool
        end

        def perform_v0_1_0(arguments)
          execute_graphql_tool(arguments)
        end
      end
    end
  end
end
