# frozen_string_literal: true

module Types
  module Ai
    module ModelBoundary
      # rubocop: disable Graphql/AuthorizeTypes -- authorization in the query and mutation that return it
      class BlockedModelType < ::Types::BaseObject
        graphql_name 'AiModelBoundaryBlockedModel'
        description 'Base model blocked by a model boundary.'

        authorize_granular_token parent_authorizes: :read_model_boundary

        field :base_model, GraphQL::Types::String, null: false,
          description: 'Blocked base model.'

        field :reason, ::Types::Ai::ModelBoundary::BlockReasonEnum, null: false,
          description: 'Why the model is blocked.'

        field :set_by, GraphQL::Types::String, null: false,
          description: 'Full path of the group or project that set the rule, or `instance`.'
      end
      # rubocop: enable Graphql/AuthorizeTypes
    end
  end
end
