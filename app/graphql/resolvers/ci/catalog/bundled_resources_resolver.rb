# frozen_string_literal: true

module Resolvers
  module Ci
    module Catalog
      class BundledResourcesResolver < BaseResolver
        type ::Types::Ci::Catalog::BundledResourceType.connection_type, null: true

        argument :search, GraphQL::Types::String,
          required: false,
          description: 'Search term to filter the bundled catalog resources by name or description.'

        argument :sort, ::Types::Ci::Catalog::BundledResourceSortEnum,
          required: false,
          description: 'Sort bundled catalog resources by given criteria. Defaults to the order they were added.'

        def resolve(search: nil, sort: nil)
          return ::Ci::Catalog::BundledResource.none unless bundled_components_enabled?

          ::Ci::Catalog::Listing.new(current_user).bundled_resources(search: search, sort: sort)
        end

        private

        def bundled_components_enabled?
          Feature.enabled?(:ci_catalog_bundled_components, current_user)
        end
      end
    end
  end
end
