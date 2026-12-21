# frozen_string_literal: true

module PackageMetadata
  module DataStore
    module Queries
      module PublishedVersions
        module_function

        # @note One purl type per call, so the query reads only that registry's partition.
        # @param purl_type [String, Symbol] a key of Enums::Sbom.purl_types
        # @param names_and_versions [Array<Array(String, String)>] name and version pairs
        # @return [ActiveRecord::Relation<PackageMetadata::PublishedVersion>] the versions found;
        #   a pair with no row is absent
        # @raise [KeyError] if purl_type is not a key of Enums::Sbom.purl_types
        def published_versions(purl_type, names_and_versions)
          ::PackageMetadata::PublishedVersion.by_purl_type_and_name_versions(purl_type, names_and_versions)
        end
      end
    end
  end
end
