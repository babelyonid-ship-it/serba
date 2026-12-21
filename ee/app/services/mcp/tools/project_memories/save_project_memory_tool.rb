# frozen_string_literal: true

module Mcp
  module Tools
    module ProjectMemories
      class SaveProjectMemoryTool < ::Mcp::Tools::Base::GraphqlTool
        include ProjectMemoryTool

        register_version VERSIONS[:v0_1_0], {
          graphql_operation: load_graphql('project_memories/save_project_memory.mutation.graphql')
        }

        def build_variables
          {
            input: {
              projectPath: project.full_path,
              summary: params[:summary],
              content: params[:content],
              replaces: params[:replaces]
            }.compact
          }
        end

        private

        def process_result(result)
          processed_result = super
          return processed_result if processed_result[:isError]

          # A token without read_ai_project_memory gets a null memory after the save.
          return processed_result if processed_result.dig(:structuredContent, 'memory').present?

          mutation_response_without_details('Operation returned no data', retry_warning: true)
        end
      end
    end
  end
end
