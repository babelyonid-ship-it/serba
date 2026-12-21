# frozen_string_literal: true

module Types
  module Geo
    # rubocop:disable Graphql/AuthorizeTypes -- because it is only accessible through a registry type
    class RegistryLinkType < BaseObject
      graphql_name 'GeoRegistryLink'
      description 'Represents a link related to the model record of a Geo registry.'

      authorize_granular_token parent_authorizes: :read_geo_registry

      field :path, GraphQL::Types::String, null: false, hash_key: :link,
        description: 'Path of the link on the instance, or the URL of an external link.'
      field :text, GraphQL::Types::String, null: false,
        description: 'Text to display for the link.'
      field :type, Types::Geo::RegistryLinkTypeEnum, null: false,
        description: 'Type of the link.'
    end
    # rubocop:enable Graphql/AuthorizeTypes
  end
end
