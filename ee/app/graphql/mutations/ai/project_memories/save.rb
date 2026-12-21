# frozen_string_literal: true

module Mutations
  module Ai
    module ProjectMemories
      class Save < BaseMutation
        graphql_name 'AiProjectMemorySave'
        feature_category :duo_agent_platform
        description 'Saves a project-level AI memory entry for the current user.'

        include WritesProjectMemory

        authorize :create_ai_project_memory
        authorize_granular_token permissions: :create_ai_project_memory,
          boundary_argument: :project_path, boundary_type: :project

        argument :summary, GraphQL::Types::String,
          required: true,
          description: copy_field_description(::Types::Ai::ProjectMemoryType, :summary)

        argument :content, GraphQL::Types::String,
          required: true,
          description: copy_field_description(::Types::Ai::ProjectMemoryType, :content)

        argument :replaces, [GraphQL::Types::String],
          required: false,
          validates: { length: { maximum: ::Ai::ProjectMemories::BaseService::MAX_IDS } },
          description: 'Opaque IDs of the entries this entry replaces. They are deleted in the same ' \
            'transaction. Interactive sessions only, at most ' \
            "#{::Ai::ProjectMemories::BaseService::MAX_IDS} IDs."

        field :memory, ::Types::Ai::ProjectMemoryType,
          null: true,
          scopes: [:api, :read_api, :ai_workflows],
          description: 'Saved entry.'

        def resolve(project_path:, **params)
          project = authorized_find!(project_path)
          response = ::Ai::ProjectMemories::SaveService.new(
            project: project,
            current_user: current_user,
            access_token: context[:access_token],
            params: params
          ).execute

          return { memory: response.payload[:memory], errors: [] } if response.success?

          raise_rate_limited!(response)

          { memory: nil, errors: [response.message] }
        end
      end
    end
  end
end
