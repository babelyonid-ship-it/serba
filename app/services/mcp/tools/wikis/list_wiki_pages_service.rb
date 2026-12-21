# frozen_string_literal: true

module Mcp
  module Tools
    module Wikis
      class ListWikiPagesService < Base::GraphqlService
        register_version VERSIONS[:v0_1_0], {
          toolset: :wikis,
          human_description: 'List wiki pages in a GitLab project or group.',
          description: 'List the wiki pages of a GitLab project or group. Provide exactly one of project_id or ' \
            'group_id. Returns each page title, slug, and web URL, never page content; use get_wiki_page ' \
            'to read one page. Each call returns one page of results; when end_cursor is present, pass it ' \
            'as after to fetch the next page. To find pages by their content, use search with scope ' \
            'wiki_blobs. Group wikis are available only on tiers that include them.',
          annotations: {
            title: 'List wiki pages',
            readOnlyHint: true,
            idempotentHint: true,
            openWorldHint: false
          },
          input_schema: {
            type: 'object',
            properties: {
              project_id: {
                type: 'string',
                description: 'ID or path of the project. Required if group_id is not provided.'
              },
              group_id: {
                type: 'string',
                description: 'ID or path of the group. Required if project_id is not provided.'
              },
              **Mcp::Tools::Concerns::CursorPagination.input_schema_params(items: 'wiki pages', cursor_style: :metadata)
            }
          }
        }

        protected

        def graphql_tool_class
          Mcp::Tools::Wikis::ListWikiPagesTool
        end

        def perform_v0_1_0(arguments)
          execute_graphql_tool(arguments)
        end
      end
    end
  end
end
