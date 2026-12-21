# frozen_string_literal: true

module Types
  module Ai
    module ModelBoundary
      # rubocop: disable Graphql/AuthorizeTypes -- authorization in the query and mutation that return it
      class BlockedFamilyType < ::Types::BaseObject
        graphql_name 'AiModelBoundaryBlockedFamily'
        description 'Model family blocked by a model boundary.'

        authorize_granular_token parent_authorizes: :read_model_boundary

        field :family, GraphQL::Types::String, null: false,
          description: 'Blocked model family, for example `Claude`.'

        field :set_by, GraphQL::Types::String, null: false,
          description: 'Full path of the group or project that set the rule, or `instance`.'
      end
      # rubocop: enable Graphql/AuthorizeTypes
    end
  end
end
