# frozen_string_literal: true

module Mutations
  module Ai
    module ProjectMemories
      class Delete < BaseMutation
        graphql_name 'AiProjectMemoryDelete'
        feature_category :duo_agent_platform
        description 'Deletes a project-level AI memory entry of the current user.'

        include WritesProjectMemory

        authorize :delete_ai_project_memory
        authorize_granular_token permissions: :delete_ai_project_memory,
          boundary_argument: :project_path, boundary_type: :project

        argument :id, GraphQL::Types::String,
          required: true,
          description: 'Opaque ID of the entry to delete.'

        def resolve(project_path:, id:)
          project = authorized_find!(project_path)
          response = ::Ai::ProjectMemories::DeleteService.new(
            project: project,
            current_user: current_user,
            access_token: context[:access_token],
            params: { id: id }
          ).execute

          return { errors: [] } if response.success?

          raise_rate_limited!(response)

          { errors: [response.message] }
        end
      end
    end
  end
end
