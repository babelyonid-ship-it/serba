# frozen_string_literal: true

module Mcp
  module Tools
    module ProjectMemories
      class ListProjectMemoriesService < Base::GraphqlService
        include ProjectMemoryService

        register_version VERSIONS[:v0_1_0], {
          toolset: :duo_agent_platform,
          human_description: 'List your project memory entries in a project.',
          description: "List the user's project memory entries in a project, newest first, with their ID, " \
            'summary and creation time. Project memory holds short notes saved in earlier sessions in this ' \
            'project, such as workarounds and gotchas. Ask for 20 entries or fewer, and read the next page ' \
            'with after only when you need older entries. Call get_project_memory for the full content of an ' \
            'entry that looks relevant.',
          input_schema: {
            type: 'object',
            required: %w[project_id],
            properties: {
              project_id: PROJECT_ID_PROPERTY,
              **::Mcp::Tools::Concerns::CursorPagination.input_schema_params(items: 'entries')
            }
          },
          annotations: {
            title: 'List project memories',
            readOnlyHint: true,
            idempotentHint: true,
            openWorldHint: false
          }
        }

        protected

        override :perform_default
        def perform_default(arguments = {})
          execute_graphql_tool(arguments)
        end

        private

        def graphql_tool_class
          ::Mcp::Tools::ProjectMemories::ListProjectMemoriesTool
        end
      end
    end
  end
end
