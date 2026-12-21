# frozen_string_literal: true

module Security
  class StoreGroupedSbomScansService < StoreGroupedScansService
    extend ::Gitlab::Utils::Override

    private

    # @note StoreScansService already built and memoized every SBOM report to group the artifacts, so
    #   parsing one artifact at a time would only build each report again.
    override :sorted_artifacts
    def sorted_artifacts
      @sorted_artifacts ||= artifacts.sort { |a, b| ScanArtifactComparator.compare(a, b) }
    end

    override :store_scan_for
    def store_scan_for(artifact, deduplicate)
      report_scans.concat(artifact.security_reports.filter_map(&:scan))

      StoreSbomScanService.execute(artifact, known_keys, deduplicate)
    end
  end
end
