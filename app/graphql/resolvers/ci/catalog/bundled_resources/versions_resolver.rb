# frozen_string_literal: true

module Resolvers
  module Ci
    module Catalog
      module BundledResources
        class VersionsResolver < BaseResolver
          type Types::Ci::Catalog::BundledResources::VersionType.connection_type, null: true

          argument :name, GraphQL::Types::String,
            required: false,
            description: 'Name of the version (for example, `1.2.0`).'

          argument :search, GraphQL::Types::String,
            required: false,
            description: 'Search term to filter versions by name.'

          extras [:lookahead]

          alias_method :bundled_resource, :object

          def resolve(lookahead:, name: nil, search: nil)
            limit = per_resource_limit(lookahead)
            return fetch_latest_versions(limit) if limit && name.nil? && search.nil?

            versions = bundled_resource.versions.order_by_semantic_version_and_id_desc
            versions = versions.by_name(name) if name
            versions = versions.search_by_version(search) if search

            offset_pagination(versions)
          end

          private

          # @note Batches a plain first page across every resource in the request into one query.
          def fetch_latest_versions(limit)
            BatchLoader::GraphQL.for(bundled_resource).batch(key: limit, default_value: []) do |resources, loader|
              versions = ::Ci::Catalog::BundledResources::Version.latest_for_bundled_resources(resources, limit: limit)
              resources_by_id = resources.index_by(&:id)

              versions.group_by(&:catalog_bundled_resource_id).each do |resource_id, resource_versions|
                resource = resources_by_id[resource_id]
                resource_versions.each { |version| version.bundled_resource = resource }

                loader.call(resource, resource_versions)
              end
            end
          end

          def per_resource_limit(lookahead)
            arguments = lookahead.arguments
            return if arguments.values_at(:after, :before, :last).any?
            return if lookahead.selects?(:count)

            max_page_size = context.schema.default_max_page_size

            (arguments[:first] || max_page_size).clamp(0, max_page_size) + 1
          end
        end
      end
    end
  end
end
