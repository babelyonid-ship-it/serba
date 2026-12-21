# frozen_string_literal: true

module Types
  module Ci
    # rubocop: disable Graphql/AuthorizeTypes
    class ProjectVariableConnectionType < GraphQL::Types::Relay::BaseConnection
      field :limit, GraphQL::Types::Int,
        null: false,
        description: 'Maximum number of CI/CD variables the project can have, or 0 for no limit. ' \
          'Includes the variable count limit when the `ci_project_variable_limits` feature flag is enabled ' \
          'and the `ci_variable_count_limit_override` feature flag is disabled.'

      def limit
        ::Ci::Variable.max_variable_count_for(object.parent)
      end
    end
    # rubocop: enable Graphql/AuthorizeTypes
  end
end
