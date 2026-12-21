# frozen_string_literal: true

module Mcp
  module Tools
    module ProjectMemories
      class ListProjectMemoriesTool < ::Mcp::Tools::Base::GraphqlTool
        include ProjectMemoryTool
        include ::Mcp::Tools::Concerns::CursorPagination

        register_version VERSIONS[:v0_1_0], {
          graphql_operation: load_graphql('project_memories/list_project_memories.query.graphql')
        }

        def build_variables
          { projectPath: project.full_path, **resolve_pagination_direction }.compact
        end

        private

        def process_result(result)
          processed_result = super
          return processed_result if processed_result[:isError]

          connection = processed_result.dig(:structuredContent, 'aiMemories')
          return resource_not_found_error unless connection

          memories_response({ 'memories' => connection['nodes'], 'pageInfo' => connection['pageInfo'] })
        end
      end
    end
  end
end
