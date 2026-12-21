# frozen_string_literal: true

module Mcp
  module Tools
    module ProjectMemories
      class DeleteProjectMemoryTool < ::Mcp::Tools::Base::GraphqlTool
        include ProjectMemoryTool

        register_version VERSIONS[:v0_1_0], {
          graphql_operation: load_graphql('project_memories/delete_project_memory.mutation.graphql')
        }

        def build_variables
          { input: { projectPath: project.full_path, id: params[:memory_id] } }
        end
      end
    end
  end
end
