# frozen_string_literal: true

module Types
  module Ci
    module Catalog
      module Resources
        # rubocop: disable Graphql/AuthorizeTypes -- Authorization is handled by VersionType
        class ComponentType < BaseObject
          graphql_name 'CiCatalogResourceComponent'
          feature_category :pipeline_composition

          include ::Types::Ci::Catalog::ComponentInputs

          authorize_granular_token parent_authorizes: :read_catalog_resource

          field :id, ::Types::GlobalIDType[::Ci::Catalog::Resources::Component], null: false,
            description: 'ID of the component.'

          field :name, GraphQL::Types::String, null: true,
            description: 'Name of the component.'

          field :include_path, GraphQL::Types::String, null: true,
            description: 'Path used to include the component.'

          field :description, GraphQL::Types::String, null: true,
            description: 'Description of the component.'

          field :inputs, [Types::Ci::Inputs::SpecType], null: true,
            description: 'Inputs for the component.'

          field :last_30_day_usage_count, GraphQL::Types::Int, null: true,
            description: 'Number of unique projects that used this version of the component ' \
              'in a pipeline by using `include` in the last 30 days.'

          def description
            object.spec['description']
          end
        end
      end
      # rubocop: enable Graphql/AuthorizeTypes
    end
  end
end
