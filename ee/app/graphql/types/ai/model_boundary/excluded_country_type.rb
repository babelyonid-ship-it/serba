# frozen_string_literal: true

module Types
  module Ai
    module ModelBoundary
      # rubocop: disable Graphql/AuthorizeTypes -- authorization in the query and mutation that return it
      class ExcludedCountryType < ::Types::BaseObject
        graphql_name 'AiModelBoundaryExcludedCountry'
        description 'Developer country excluded by a model boundary.'

        authorize_granular_token parent_authorizes: :read_model_boundary

        field :country, GraphQL::Types::String, null: false,
          description: 'ISO 3166-1 alpha-2 code of the excluded developer country.'

        field :set_by, GraphQL::Types::String, null: false,
          description: 'Full path of the group or project that set the rule, or `instance`.'
      end
      # rubocop: enable Graphql/AuthorizeTypes
    end
  end
end
