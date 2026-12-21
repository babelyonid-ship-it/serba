# frozen_string_literal: true

module Types
  module Ai
    module ModelBoundary
      class BlockedModelInputType < BaseInputObject
        graphql_name 'AiModelBoundaryBlockedModelInput'
        description 'Base model to block, with the reason.'

        argument :base_model, GraphQL::Types::String,
          required: true,
          description: 'Base model to block. Blocks every provider variant of the model.'

        argument :reason, ::Types::Ai::ModelBoundary::BlockReasonEnum,
          required: true,
          description: 'Why the model is blocked.'
      end
    end
  end
end
