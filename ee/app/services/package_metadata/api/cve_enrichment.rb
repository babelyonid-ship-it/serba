# frozen_string_literal: true

module PackageMetadata
  module API
    # EPSS and known-exploit data for one CVE.
    class CveEnrichment < Data.define(:cve, :epss_score, :is_known_exploit)
      CVE_REGEX = ::PackageMetadata::CveEnrichment::CVE_REGEX

      # @param record [PackageMetadata::CveEnrichment]
      # @return [API::CveEnrichment]
      def self.from_record(record)
        new(cve: record.cve, epss_score: record.epss_score, is_known_exploit: record.is_known_exploit)
      end
    end
  end
end
