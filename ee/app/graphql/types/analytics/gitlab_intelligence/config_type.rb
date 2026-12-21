# frozen_string_literal: true

module Types
  module Analytics
    module GitlabIntelligence
      # rubocop: disable Graphql/AuthorizeTypes -- the resolver returns it only to a user with read_gitlab_intelligence
      class ConfigType < BaseObject
        graphql_name 'GitlabIntelligenceConfig'
        description 'Configuration of the GitLab Intelligence app'

        authorize_granular_token permissions: :read_gitlab_intelligence, boundary: :instance, boundary_type: :instance

        field :data_source_clickhouse, GraphQL::Types::Boolean,
          null: false,
          description: 'Indicates analytics read from ClickHouse.'
      end
      # rubocop: enable Graphql/AuthorizeTypes
    end
  end
end
