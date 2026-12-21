# frozen_string_literal: true

module Types
  module Ai
    module ModelBoundary
      # rubocop: disable Graphql/AuthorizeTypes -- authorization in the query and mutation that return it
      class BlockedProviderType < ::Types::BaseObject
        graphql_name 'AiModelBoundaryBlockedProvider'
        description 'Model provider blocked by a model boundary.'

        authorize_granular_token parent_authorizes: :read_model_boundary

        field :provider, GraphQL::Types::String, null: false,
          description: 'Blocked provider, for example `Bedrock`.'

        field :set_by, GraphQL::Types::String, null: false,
          description: 'Full path of the group or project that set the rule, or `instance`.'
      end
      # rubocop: enable Graphql/AuthorizeTypes
    end
  end
end
