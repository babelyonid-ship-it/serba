# frozen_string_literal: true

module Types
  module Ai
    module ModelBoundary
      class BlockReasonEnum < BaseEnum
        graphql_name 'AiModelBoundaryBlockReason'
        description 'Why a model is blocked by a model boundary.'

        value 'COST', value: 'cost', description: 'Model costs too much.'
        value 'NO_ZDR', value: 'no_zdr', description: 'Model does not support zero data retention.'
        value 'OTHER', value: 'other', description: 'Another reason.'
      end
    end
  end
end
