# frozen_string_literal: true

module Types
  module Ai
    module Catalog
      # rubocop: disable Graphql/AuthorizeTypes -- Always public
      class BuiltInToolType < ::Types::BaseObject
        graphql_name 'AiCatalogBuiltInTool'
        description 'An AI catalog built-in tool'

        # A static, public catalog with no owner. The agent create and update mutations also load
        # it through `loads:`, where `read_ai_catalog_item` is not checked.
        authorize_granular_token parent_authorizes: :read_ai_catalog_item

        field :description, String, null: false, description: 'Description of the built-in tool.'
        field :id, ::Types::GlobalIDType[::Ai::Catalog::BuiltInTool], null: false,
          description: 'Global ID of the built-in tool.'
        field :name, String, null: false, description: 'Name of the built-in tool.'
        field :title, String, null: false, description: 'Title of the built-in tool.'
      end
      # rubocop: enable Graphql/AuthorizeTypes
    end
  end
end
