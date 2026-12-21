# frozen_string_literal: true

module Mcp
  module Tools
    module Wikis
      class ListWikiPageVersionsService < Base::GraphqlService
        register_version VERSIONS[:v0_1_0], {
          toolset: :wikis,
          human_description: 'List versions of a wiki page in a GitLab project or group.',
          description: 'List the revision history (most recent first) of a wiki page in a GitLab project or ' \
            'group. Identify the container with exactly one of project_id or group_id.',
          annotations: {
            title: 'List wiki page versions',
            readOnlyHint: true,
            destructiveHint: false,
            idempotentHint: true,
            openWorldHint: false
          },
          input_schema: {
            type: 'object',
            required: %w[slug],
            properties: {
              slug: {
                type: 'string',
                description: 'URL slug of the wiki page.'
              },
              project_id: {
                type: 'string',
                description: 'ID or path of the project. Required if group_id is not provided.'
              },
              group_id: {
                type: 'string',
                description: 'ID or path of the group. Required if project_id is not provided.'
              },
              **Mcp::Tools::Concerns::CursorPagination.input_schema_params(
                items: 'wiki page versions',
                cursor_style: :metadata
              )
            }
          }
        }

        protected

        def graphql_tool_class
          Mcp::Tools::Wikis::ListWikiPageVersionsTool
        end

        def perform_v0_1_0(arguments)
          execute_graphql_tool(arguments)
        end
      end
    end
  end
end
