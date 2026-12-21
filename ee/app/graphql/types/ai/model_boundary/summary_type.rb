# frozen_string_literal: true

module Types
  module Ai
    module ModelBoundary
      # rubocop: disable Graphql/AuthorizeTypes -- authorization in the query and mutation that return it
      class SummaryType < ::Types::BaseObject
        graphql_name 'AiModelBoundarySummary'
        description 'Counts of the models a model boundary allows and blocks.'

        authorize_granular_token parent_authorizes: :read_model_boundary

        field :total, GraphQL::Types::Int, null: false,
          description: 'Number of GitLab-hosted base models.'

        field :allowed, GraphQL::Types::Int, null: false,
          description: 'Number of base models the boundary allows.'

        field :blocked_by_rule, [::Types::Ai::ModelBoundary::RuleCountType], null: false,
          description: 'Number of blocked base models for each rule that blocks one.'
      end
      # rubocop: enable Graphql/AuthorizeTypes
    end
  end
end
