# frozen_string_literal: true

module ArtifactRegistry
  module Formats
    Format = Data.define(:name, :collection, :package_class, :file_class, :version_statistics, :artifact_filters)

    # The client keywords each list filter sends. A format lists a filter only once Artifact Registry
    # applies it there, because a list ignores a parameter it does not parse and returns unfiltered rows.
    ARTIFACT_FILTER_KEYWORDS = {
      search: %i[search].freeze,
      published: %i[created_after created_before].freeze,
      last_downloaded: %i[last_downloaded_before].freeze,
      size: %i[size_min size_max].freeze
    }.freeze

    REGISTRY = [
      Format.new(name: 'maven', collection: 'packages', package_class: MavenPackage, file_class: MavenFile,
        version_statistics: true, artifact_filters: [].freeze),
      Format.new(name: 'npm', collection: 'packages', package_class: NpmPackage, file_class: NpmFile,
        version_statistics: true, artifact_filters: [].freeze),
      Format.new(name: 'debian', collection: 'packages', package_class: DebianPackage, file_class: nil,
        version_statistics: false, artifact_filters: [].freeze),
      Format.new(name: 'rpm', collection: 'packages', package_class: RpmPackage, file_class: nil,
        version_statistics: false, artifact_filters: %i[search].freeze),
      Format.new(name: 'go', collection: 'packages', package_class: GoPackage, file_class: nil,
        version_statistics: true, artifact_filters: [].freeze),
      Format.new(name: 'docker', collection: 'images', package_class: nil, file_class: nil,
        version_statistics: false, artifact_filters: [].freeze),
      Format.new(name: 'oci', collection: 'images', package_class: nil, file_class: nil,
        version_statistics: false, artifact_filters: [].freeze)
    ].index_by(&:name).freeze

    PACKAGE_FORMATS = REGISTRY.values.select { |format| format.collection == 'packages' }.map(&:name).freeze
    IMAGE_FORMATS = REGISTRY.values.select { |format| format.collection == 'images' }.map(&:name).freeze
    FILE_FORMATS = REGISTRY.values.select(&:file_class).map(&:name).freeze
    VERSION_STATISTICS_FORMATS = REGISTRY.values.select(&:version_statistics).map(&:name).freeze
    ARTIFACT_FORMATS = (PACKAGE_FORMATS + IMAGE_FORMATS).freeze
    GATED_FORMATS = %w[go rpm debian].freeze

    class << self
      def package_class(format)
        fetch(format, PACKAGE_FORMATS, :package_class)
      end

      def file_class(format)
        fetch(format, PACKAGE_FORMATS, :file_class)
      end

      def collection(format)
        fetch(format, ARTIFACT_FORMATS, :collection)
      end

      def artifact_filters(format)
        fetch(format, ARTIFACT_FORMATS, :artifact_filters)
      end

      def enabled?(format, organization)
        return true unless GATED_FORMATS.include?(format)

        ::Feature.enabled?(:artifact_registry_go_debian_rpm, organization)
      end

      def refused_artifact_filter(allowed, filters)
        keywords = allowed.flat_map { |filter| ARTIFACT_FILTER_KEYWORDS.fetch(filter) }

        filters.compact.keys.find { |keyword| keywords.exclude?(keyword) }
      end

      private

      def fetch(format, allowed, attribute)
        raise ArgumentError, "format must be one of: #{allowed.join(', ')}" unless allowed.include?(format)

        REGISTRY[format].to_h[attribute] || raise(ArgumentError, "format #{format} has no #{attribute}")
      end
    end
  end
end
