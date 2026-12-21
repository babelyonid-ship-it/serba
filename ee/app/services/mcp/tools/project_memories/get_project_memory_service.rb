# frozen_string_literal: true

module Mcp
  module Tools
    module ProjectMemories
      class GetProjectMemoryService < Base::GraphqlService
        include ProjectMemoryService

        register_version VERSIONS[:v0_1_0], {
          toolset: :duo_agent_platform,
          human_description: 'Get the full content of your project memory entries.',
          description: "Get the full content of the user's project memory entries in a project, by ID. " \
            'Use the IDs from list_project_memories.',
          input_schema: {
            type: 'object',
            required: %w[project_id memory_ids],
            properties: {
              project_id: PROJECT_ID_PROPERTY,
              memory_ids: {
                type: 'array',
                description: 'Opaque IDs of the entries, as returned by list_project_memories.',
                items: { type: 'string' },
                minItems: 1,
                maxItems: ::Ai::ProjectMemories::BaseService::MAX_IDS
              }
            }
          },
          annotations: {
            title: 'Get project memory',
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
          ::Mcp::Tools::ProjectMemories::GetProjectMemoryTool
        end
      end
    end
  end
end
