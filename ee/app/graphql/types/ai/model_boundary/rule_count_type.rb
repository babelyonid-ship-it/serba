# frozen_string_literal: true

module Types
  module Ai
    module ModelBoundary
      # rubocop: disable Graphql/AuthorizeTypes -- authorization in the query and mutation that return it
      class RuleCountType < ::Types::BaseObject
        graphql_name 'AiModelBoundaryRuleCount'
        description 'How many models one rule of a model boundary blocks.'

        authorize_granular_token parent_authorizes: :read_model_boundary

        field :rule, GraphQL::Types::String, null: false,
          description: 'Rule that blocks the models, for example `boundary.family`.'

        field :count, GraphQL::Types::Int, null: false,
          description: 'Number of models the rule blocks first.'
      end
      # rubocop: enable Graphql/AuthorizeTypes
    end
  end
end
