# frozen_string_literal: true

module Ci
  module Catalog
    module BundledResources
      class Version < ::ApplicationRecord
        include CacheMarkdownField
        include SemanticVersionable

        self.table_name = 'catalog_bundled_resource_versions'

        ignore_columns :file_store, remove_with: '19.7', remove_after: '2026-11-14'

        belongs_to :bundled_resource, class_name: 'Ci::Catalog::BundledResource',
          foreign_key: :catalog_bundled_resource_id, inverse_of: :versions, optional: false
        has_many :components, class_name: 'Ci::Catalog::BundledResources::Component',
          foreign_key: :catalog_bundled_version_id, inverse_of: :version

        cache_markdown_field :readme, storage: :external
        mount_external_storage ::Ci::Catalog::BundledResources::ReadmeUploader

        validates :semver_prerelease, length: { maximum: 255 }

        scope :for_bundled_resources, ->(bundled_resource_ids) {
          where(catalog_bundled_resource_id: bundled_resource_ids)
        }
        scope :with_semver, -> { where.not(semver_major: nil) }
        scope :without_prerelease, -> { where(semver_prerelease: nil) }
        # The id makes the order total, so offset pages never overlap.
        scope :order_by_semantic_version_and_id_desc, -> { order_by_semantic_version_desc.order(id: :desc) }
        scope :search_by_version, ->(term) {
          sanitized_term = sanitize_sql_like(term)
          where(
            "concat_ws('.', semver_major, semver_minor, semver_patch) " \
              "|| COALESCE('-' || semver_prerelease, '') ILIKE :term",
            term: "%#{sanitized_term}%"
          )
        }
        scope :preload_bundled_resource_and_components, -> { preload(:bundled_resource, :components) }

        class << self
          def latest(major = nil, minor = nil)
            raise ArgumentError, 'semver minor version used without major version' if minor.present? &&
              major.blank?

            relation = with_semver.without_prerelease
            relation = relation.where(semver_major: major) if major
            relation = relation.where(semver_minor: minor) if minor

            relation.order_by_semantic_version_desc.first
          end

          # @note A `v` prefix is ignored, the same as in the unique index.
          def by_name(name)
            parsed = ::Packages::SemVer.parse(name, prefixed: name.start_with?('v'))
            return none unless parsed

            where(
              semver_major: parsed.major,
              semver_minor: parsed.minor,
              semver_patch: parsed.patch,
              semver_prerelease: parsed.prerelease.presence
            )
          end

          def latest_for_bundled_resources(bundled_resources, limit:)
            resources = ::Ci::Catalog::BundledResource.arel_table
            ids = Arel::Nodes::ValuesList.new(bundled_resources.map { |resource| [resource.id] })

            top_versions = where(arel_table[:catalog_bundled_resource_id].eq(resources[:id]))
              .order_by_semantic_version_and_id_desc
              .limit(limit)

            from(Arel::Nodes::Grouping.new(ids).as("#{resources.name}(id)"))
              .joins("INNER JOIN LATERAL (#{top_versions.to_sql}) #{table_name} ON TRUE")
              .order_by_semantic_version_and_id_desc
          end
        end

        def name
          semver.to_s
        end

        def find_component(name)
          components.find_by(name: name)
        end
      end
    end
  end
end
