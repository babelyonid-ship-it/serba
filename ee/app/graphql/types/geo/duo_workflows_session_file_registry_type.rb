# frozen_string_literal: true

module Types
  module Geo
    # rubocop:disable Graphql/AuthorizeTypes -- because it is included
    class DuoWorkflowsSessionFileRegistryType < BaseObject
      graphql_name 'DuoWorkflowsSessionFileRegistry'
      feature_category :geo_replication

      include ::Types::Geo::RegistryType

      description 'Represents the Geo replication and verification state of a `duo_workflows_session_file`'

      field :duo_workflows_session_file_id, GraphQL::Types::ID, null: false,
        description: 'ID of the Duo Workflows Session File.'
    end
    # rubocop:enable Graphql/AuthorizeTypes
  end
end
