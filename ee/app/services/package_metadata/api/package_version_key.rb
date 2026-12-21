# frozen_string_literal: true

module PackageMetadata
  module API
    class PackageVersionKey < Data.define(:purl_type, :name, :version)
      # @param record [PackageMetadata::PublishedVersion]
      # @return [PackageVersionKey] the key that looks up the record
      def self.from_record(record)
        new(purl_type: record.purl_type, name: record.name, version: record.version)
      end

      # @note Every field is stored as a String, and the name in purl canonical form as ingestion stores it,
      #   so keys compare equal to the ones built from rows and the query never sees a non-text value.
      def initialize(purl_type:, name:, version:)
        name = ::Sbom::PackageUrl::Normalizer.normalize_name(type: purl_type.to_s, text: name.to_s)
        super(purl_type: purl_type.to_s, name: name, version: version.to_s)
      end
    end
  end
end
