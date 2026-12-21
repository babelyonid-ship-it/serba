# frozen_string_literal: true

module Types
  module Ai
    class ProjectMemoryType < BaseObject
      graphql_name 'AiProjectMemory'
      feature_category :duo_agent_platform
      description 'Project-level AI memory entry of the current user.'

      FIELD_SCOPES = [:api, :read_api, :ai_workflows].freeze

      authorize :read_ai_project_memory
      authorize_granular_token permissions: :read_ai_project_memory, boundary: :project, boundary_type: :project

      def self.authorization_scopes
        FIELD_SCOPES
      end

      # rubocop:disable GraphQL/FieldMethod -- Types::BaseObject#id wins over `method:`, see #id below
      field :id, GraphQL::Types::ID,
        null: false,
        scopes: FIELD_SCOPES,
        description: 'Opaque ID of the entry, in the form `<id>-<created at in epoch seconds>`.'
      # rubocop:enable GraphQL/FieldMethod

      field :summary, GraphQL::Types::String,
        null: false,
        scopes: FIELD_SCOPES,
        description: 'Summary of the entry, at most 200 characters.'

      field :content, GraphQL::Types::String,
        null: false,
        scopes: FIELD_SCOPES,
        description: 'Content of the entry, at most 2048 characters.'

      field :created_at, ::Types::TimeType,
        null: false,
        scopes: FIELD_SCOPES,
        description: 'Timestamp when the entry was created.'

      # @note Not a global ID: the opaque ID carries `created_at`, so every lookup reaches one partition.
      def id
        object.opaque_id
      end
    end
  end
end
