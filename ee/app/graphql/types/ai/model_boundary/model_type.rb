# frozen_string_literal: true

module Types
  module Ai
    module ModelBoundary
      # rubocop: disable Graphql/AuthorizeTypes -- authorization in the query and mutation that return it
      class ModelType < ::Types::BaseObject
        graphql_name 'AiModelBoundaryModel'
        description 'GitLab-hosted base model and what a model boundary does to it.'

        authorize_granular_token parent_authorizes: :read_model_boundary

        field :base_model, GraphQL::Types::String, null: false,
          description: 'Base model, which groups the provider variants of one model.'

        field :name, GraphQL::Types::String, null: false,
          description: 'Display name of the base model.'

        field :family, GraphQL::Types::String, null: true,
          description: 'Model family, for example `Claude`.'

        field :developer, GraphQL::Types::String, null: true,
          description: 'Developer of the model.'

        field :developer_country, GraphQL::Types::String, null: true,
          description: 'ISO 3166-1 alpha-2 code of the developer country.'

        field :providers, [GraphQL::Types::String], null: false,
          description: 'Providers that serve the model.'

        field :cost, GraphQL::Types::String, null: true,
          description: 'Cost indicator of the model, for example `$$$`.'

        field :status, ::Types::Ai::ModelBoundary::ModelStatusEnum, null: false,
          description: 'Whether the boundary allows the model.'

        field :rule, GraphQL::Types::String, null: true,
          description: 'First rule that blocks the model, for example `boundary.family`. Null when allowed.'

        field :set_by, GraphQL::Types::String, null: true,
          description: 'Full path of the group or project that set the blocking rule, or `instance`. ' \
            'Null when allowed.'
      end
      # rubocop: enable Graphql/AuthorizeTypes
    end
  end
end
