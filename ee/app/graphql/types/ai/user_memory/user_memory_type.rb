# frozen_string_literal: true

module Types
  module Ai
    module UserMemory
      class UserMemoryType < BaseObject
        graphql_name 'AiUserMemory'
        description 'User-level AI memory content.'

        authorize :read_ai_user_memory
        authorize_granular_token permissions: :read_ai_user_memory,
          boundary: :user, boundary_type: :user

        def self.authorization_scopes
          super + [:ai_workflows]
        end

        field :content, GraphQL::Types::String,
          null: false,
          scopes: [:api, :read_api, :ai_workflows],
          description: 'Free-form text content of the user memory.'

        field :version, GraphQL::Types::String,
          null: false,
          scopes: [:api, :read_api, :ai_workflows],
          description: 'Version of the memory content. Send it to `aiUserMemoryUpdate` to detect concurrent changes.',
          experiment: { milestone: '19.8' },
          feature_category: :duo_agent_platform

        field :updated_at, Types::TimeType,
          null: false,
          scopes: [:api, :read_api, :ai_workflows],
          description: 'Timestamp when the memory was last updated.'

        field :created_at, Types::TimeType,
          null: false,
          scopes: [:api, :read_api, :ai_workflows],
          description: 'Timestamp when the memory was created.'

        def version
          ::Ai::UserMemory::Service.version_for(object.content)
        end
      end
    end
  end
end
