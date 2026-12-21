# frozen_string_literal: true

module Types
  module Ci
    module Catalog
      module Resources
        # rubocop: disable Graphql/AuthorizeTypes -- Authorization is handled by Ci::Catalog::Resources
        class VersionType < BaseObject
          graphql_name 'CiCatalogResourceVersion'
          feature_category :pipeline_composition

          authorize_granular_token parent_authorizes: :read_catalog_resource

          include ::Gitlab::Utils::StrongMemoize

          connection_type_class Types::CountableConnectionType

          field :id, ::Types::GlobalIDType[::Ci::Catalog::Resources::Version], null: false,
            description: 'Global ID of the version.'

          field :created_at, Types::TimeType, null: true, description: 'Timestamp of when the version was created.'

          field :released_at, Types::TimeType, null: true, description: 'Timestamp of when the version was released.',
            experiment: { milestone: '16.7' }

          field :name, GraphQL::Types::String, null: true,
            description: 'Name that uniquely identifies the version within the catalog resource.'

          field :semver, SemverType, null: true,
            description: 'Semantic version information.'

          field :path, GraphQL::Types::String, null: true,
            description: 'Relative web path to the version.'

          field :author, Types::UserType, null: true, description: 'User that created the version.'

          field :commit, Types::Repositories::CommitType, null: true, complexity: 10, calls_gitaly: true,
            description: 'Commit associated with the version.'

          field :components, Types::Ci::Catalog::Resources::ComponentType.connection_type, null: true,
            description: 'Components belonging to the catalog resource.'

          field :readme, GraphQL::Types::String, null: true, calls_gitaly: true,
            description: 'Readme data.' do
              extension ::Gitlab::Graphql::Limit::FieldCallCount, limit: 1
            end

          markdown_field :readme_html, null: true,
            extensions: [{ ::Gitlab::Graphql::Limit::FieldCallCount => { limit: 1 } }],
            description: 'GitLab Flavored Markdown rendering of `readme`. ' \
              'This field can only be resolved for one version in any single request.'

          def readme
            return unless can_read_catalog_resource?

            object.readme
          end

          def readme_html_resolver
            return unless can_read_catalog_resource?

            ctx = context.to_h.dup.merge(project: object.project)
            ::MarkupHelper.markdown(object.readme, ctx, { requested_path: object.project.path })
          end

          # @note Every user loader is built before any is synced, so users load in one query too.
          def author
            BatchLoader::GraphQL.for(object).batch(key: :author) do |versions, loader|
              preload_releases(versions)

              versions.each do |version|
                loader.call(version, Gitlab::Graphql::Loaders::BatchModelLoader.new(User, version.author_id).find)
              end
            end
          end

          def commit
            BatchLoader::GraphQL.for(object).batch(key: :commit) do |versions, loader|
              preload_releases(versions)

              versions.each { |version| loader.call(version, version.commit) }
            end
          end

          # @note An Array on both flag states keeps cursors offset-based while the flag rolls out.
          def components
            return object.components.to_a unless Feature.enabled?(:ci_catalog_windowed_versions_loading,
              Feature.current_request)

            BatchLoader::GraphQL.for(object).batch do |versions, loader|
              preload_components(versions)

              versions.each { |version| loader.call(version, version.components.to_a) }
            end
          end

          private

          # @note Paths that already include releases, such as a bare `first`, run no query here.
          def preload_releases(versions)
            ActiveRecord::Associations::Preloader.new(records: versions, associations: :release).call
          end

          # @note Components are built with their version's project, so it is assigned instead of loaded.
          def preload_components(versions)
            ActiveRecord::Associations::Preloader.new(
              records: versions, associations: [:components, { project: [:route, { namespace: :route }] }]
            ).call

            versions.each do |version|
              version.components.each { |component| component.project = version.project }
            end
          end

          def can_read_catalog_resource?
            Ability.allowed?(current_user, :read_catalog_resource, object.project)
          end
          strong_memoize_attr :can_read_catalog_resource?
        end
        # rubocop: enable Graphql/AuthorizeTypes
      end
    end
  end
end
