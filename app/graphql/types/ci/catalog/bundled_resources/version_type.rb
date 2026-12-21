# frozen_string_literal: true

module Types
  module Ci
    module Catalog
      module BundledResources
        # rubocop: disable Graphql/AuthorizeTypes -- Authorization is handled by BundledResourceType
        class VersionType < BaseObject
          graphql_name 'CiCatalogBundledResourceVersion'
          feature_category :pipeline_composition
          description 'Version of a bundled CI/CD catalog resource.'

          authorize_granular_token parent_authorizes: :read_catalog_bundled_resource

          connection_type_class Types::CountableConnectionType

          field :id, ::Types::GlobalIDType[::Ci::Catalog::BundledResources::Version], null: false,
            experiment: { milestone: '19.7' },
            description: 'Global ID of the version.'

          field :name, GraphQL::Types::String, null: true,
            experiment: { milestone: '19.7' },
            description: 'Name of the version, which is its semantic version (for example, `1.2.0`).'

          field :released_at, Types::TimeType, null: true,
            experiment: { milestone: '19.7' },
            description: 'Timestamp of when the version was released.'

          field :components, Types::Ci::Catalog::BundledResources::ComponentType.connection_type, null: true,
            experiment: { milestone: '19.7' },
            description: 'Components of the version.'

          markdown_field :readme_html, null: true,
            experiment: { milestone: '19.7' },
            extensions: [{ ::Gitlab::Graphql::Limit::FieldCallCount => { limit: 1 } }],
            description: 'GitLab Flavored Markdown rendering of the readme, with relative links pointing to the ' \
              'source project. This field can only be resolved for one version in any single request.'

          def readme_html_resolver
            ::MarkupHelper.markdown_field(object, :readme, context.to_h.dup.merge(
              post_process_pipeline: ::Gitlab::Ci::Catalog::Bundle::ReadmePostProcessPipeline,
              bundled_readme_source: {
                server_fqdn: object.bundled_resource.server_fqdn,
                full_path: object.bundled_resource.full_path,
                ref: object.name
              }
            ))
          end

          def components
            BatchLoader::GraphQL.for(object).batch(default_value: []) do |versions, loader|
              preload_components(versions)

              versions.each { |version| loader.call(version, version.components.sort_by(&:name)) }
            end
          end

          private

          # @note Components share their version's resource, so it is assigned instead of loaded.
          def preload_components(versions)
            ActiveRecord::Associations::Preloader.new(
              records: versions, associations: [:components, :bundled_resource]
            ).call

            versions.each do |version|
              version.components.each { |component| component.bundled_resource = version.bundled_resource }
            end
          end
        end
        # rubocop: enable Graphql/AuthorizeTypes
      end
    end
  end
end
