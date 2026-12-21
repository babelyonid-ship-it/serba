# frozen_string_literal: true

module PackageMetadata
  class AdvisoryScanService
    include ::Gitlab::Utils::Executable

    def initialize(advisory)
      @advisory = advisory
    end

    def execute
      started_at = Time.current
      skip_redundant_scans = skip_redundant_scans?
      return if skip_redundant_scans && redundant_scan?

      complete = ::Gitlab::VulnerabilityScanning::AdvisoryScanner.scan_projects_for(advisory)

      if skip_redundant_scans && !complete
        # Dropped first, so queued copies scan again. The marker is cleared, so an unchanged import
        # does not queue it again.
        advisory.forget_scan_started!
        advisory.clear_scan_queued! if advisory.scan_queued_at?
        Gitlab::AppJsonLogger.warn(payload('Incomplete advisory scan'))
        return
      end

      advisory.clear_scan_queued! if advisory.scan_queued_at?
      advisory.record_scan_started!(started_at) if skip_redundant_scans
    end

    private

    attr_reader :advisory

    # @note A nil marker means a complete scan loaded the last change, or the advisory was never marked.
    #   A recorded scan tells the first case apart.
    def redundant_scan?
      return false if advisory.scan_queued_at?

      last_scan_started_at = advisory.last_scan_started_at
      return false if last_scan_started_at.nil?

      Gitlab::AppJsonLogger.info(payload('Skipped scan for already scanned advisory',
        last_scan_started_at: last_scan_started_at.iso8601(3)))
      true
    end

    def skip_redundant_scans?
      Feature.enabled?(:skip_redundant_advisory_scans, :instance) &&
        Feature.enabled?(:skip_unchanged_advisory_scans, :instance)
    end

    def payload(message, **extra)
      { message: message, advisory_id: advisory.id, source_xid: advisory.source_xid,
        advisory_xid: advisory.advisory_xid, **extra }
    end
  end
end
