# frozen_string_literal: true

module Mcp
  module Tools
    module ProjectMemories
      class GetProjectMemoryTool < ::Mcp::Tools::Base::GraphqlTool
        include ProjectMemoryTool

        register_version VERSIONS[:v0_1_0], {
          graphql_operation: load_graphql('project_memories/get_project_memory.query.graphql')
        }

        def build_variables
          { projectPath: project.full_path, ids: params[:memory_ids] }
        end

        private

        def process_result(result)
          processed_result = super
          return processed_result if processed_result[:isError]

          connection = processed_result.dig(:structuredContent, 'aiMemories')
          return resource_not_found_error unless connection

          memories_response({ 'memories' => connection['nodes'] })
        end
      end
    end
  end
end
