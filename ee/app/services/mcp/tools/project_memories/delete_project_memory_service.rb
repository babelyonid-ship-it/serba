# frozen_string_literal: true

module Mcp
  module Tools
    module ProjectMemories
      class DeleteProjectMemoryService < Base::GraphqlService
        include ProjectMemoryService

        register_version VERSIONS[:v0_1_0], {
          toolset: :duo_agent_platform,
          human_description: 'Delete an entry from your project memory.',
          description: "Delete one of the user's project memory entries in a project, by ID. Only interactive " \
            'sessions can delete entries. To update an entry, call save_project_memory with replaces instead.',
          input_schema: {
            type: 'object',
            required: %w[project_id memory_id],
            properties: {
              project_id: PROJECT_ID_PROPERTY,
              memory_id: {
                type: 'string',
                description: 'Opaque ID of the entry, as returned by list_project_memories.'
              }
            }
          },
          annotations: {
            title: 'Delete project memory',
            readOnlyHint: false,
            destructiveHint: true,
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
          ::Mcp::Tools::ProjectMemories::DeleteProjectMemoryTool
        end
      end
    end
  end
end
