# frozen_string_literal: true

module Types
  module Ai
    module ModelBoundary
      class ModelStatusEnum < BaseEnum
        graphql_name 'AiModelBoundaryModelStatus'
        description 'Whether a model boundary allows a model.'

        value 'ALLOWED', value: 'allowed', description: 'No rule of the boundary blocks the model.'
        value 'BLOCKED', value: 'blocked', description: 'Rule of the boundary blocks the model.'
      end
    end
  end
end
