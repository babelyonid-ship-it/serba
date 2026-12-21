# frozen_string_literal: true

module Security
  class StoreGroupedScansService < ::BaseService
    include ::Gitlab::ExclusiveLeaseHelpers
    include ::Gitlab::Utils::StrongMemoize

    # Raised instead of waiting for the lease, so Sidekiq retries the job with a backoff
    # and the Sidekiq thread is not blocked. See Security::StoreScansWorker.
    LeaseTakenError = Class.new(::Gitlab::SidekiqMiddleware::RetryError)

    # Holds what ScanArtifactComparator reads: the job, and a copy of the report with only its scanner.
    # The comparator reads the report only on a source priority tie, so the report is parsed on first read.
    class SortKey
      include ::Gitlab::Utils::StrongMemoize

      attr_reader :artifact

      delegate :job, to: :artifact

      def initialize(artifact)
        @artifact = artifact
      end

      # @note This parse validates, because an invalid report has no scanner and sorts last.
      def security_report
        report = artifact.security_report(validate: true)

        report && scanner_only_copy(report)
      ensure
        artifact.clear_security_report
      end
      strong_memoize_attr :security_report

      private

      def scanner_only_copy(report)
        report.clone_as_blank.tap { |copy| copy.scanner = report.scanner }
      end
    end
    private_constant :SortKey

    LEASE_TTL = 30.minutes
    LEASE_NAMESPACE = "store_grouped_scans"

    def self.execute(artifacts, pipeline, file_type, lease_owner: nil)
      new(artifacts, pipeline, file_type, lease_owner: lease_owner).execute
    end

    def initialize(artifacts, pipeline, file_type, lease_owner: nil)
      @artifacts = artifacts
      @pipeline = pipeline
      @known_keys = Set.new
      @file_type = file_type&.to_s
      @lease_owner = lease_owner
    end

    def execute
      scan_result = with_store_lease do |lease|
        sorted_artifacts.reduce(false) do |deduplicate, artifact|
          store_scan_for(artifact, deduplicate).tap { lease.renew if reentrant_lease? }
        end
      end

      record_error_rate
      scan_result
    rescue Gitlab::ExclusiveLeaseHelpers::FailedToObtainLockError
      raise LeaseTakenError, "Another job is storing the #{file_type} scans of pipeline #{pipeline.id}"
    rescue Gitlab::Ci::Parsers::ParserError => error
      Gitlab::ErrorTracking.track_exception(error)
    ensure
      artifacts.each(&:clear_security_report)
    end

    private

    attr_reader :artifacts, :pipeline, :known_keys, :file_type, :lease_owner

    def with_store_lease(&block)
      return with_reentrant_lease(&block) if reentrant_lease?

      in_lock(lease_key, ttl: LEASE_TTL, retries: 0) { |_retried, lease| yield lease }
    end

    # The Sidekiq job ID does not change between retries, so a lease with our job ID is renewed.
    # A requeued job can rarely run while its earlier run is still alive; both runs then store scans.
    def with_reentrant_lease
      lease = Gitlab::ExclusiveLease.new(lease_key, timeout: LEASE_TTL, uuid: lease_owner)

      raise FailedToObtainLockError, 'Failed to obtain a lock' unless lease.try_obtain || lease.renew

      yield lease
    ensure
      lease.cancel
    end

    def reentrant_lease?
      return false if lease_owner.blank?

      Feature.enabled?(:store_scans_reentrant_lease, pipeline.project)
    end
    strong_memoize_attr :reentrant_lease?

    def lease_key
      "#{LEASE_NAMESPACE}:#{pipeline.id}:#{file_type}"
    end

    # @note Parses one artifact at a time and keeps only what the comparator reads, so the reports
    #   of all artifacts are not in memory together. See https://gitlab.com/gitlab-org/gitlab/-/issues/617809.
    def sorted_artifacts
      @sorted_artifacts ||= artifacts.map { |artifact| SortKey.new(artifact) }
        .sort { |a, b| ScanArtifactComparator.compare(a, b) }
        .map(&:artifact)
    end

    # For most artifact types security_reports returns a single-element array and
    # this reduces to the original one-scan-per-artifact behavior. For multi-run
    # SARIF artifacts it iterates each report and stores a separate Security::Scan
    # per run, keyed by scanner_external_id in the unique index.
    def store_scan_for(artifact, deduplicate)
      reports = artifact.security_reports(validate: true)
      report_scans.concat(reports.filter_map(&:scan))

      reports.reduce(deduplicate) do |dedup, report|
        StoreScanService.execute(artifact, known_keys, dedup, report: report)
      end
    ensure
      artifact.clear_security_report
    end

    # @note record_error_rate reads these scans, so it does not need the reports to stay in memory.
    def report_scans
      @report_scans ||= []
    end

    def record_error_rate
      return if Feature.disabled?(:security_scan_error_rate, Feature.current_request, type: :wip)

      report_scans.each do |scan|
        feature_category = Enums::Vulnerability.report_type_feature_category(scan.type)

        Gitlab::Metrics::SecurityScanSlis.error_rate.increment(
          labels: { scan_type: scan.type, feature_category: feature_category },
          # https://gitlab.com/gitlab-org/security-products/security-report-schemas/-/blob/941f497a3824d4393eb8a7efced497f738895ab4/src/security-report-format.json#L128
          error: scan.status != "success"
        )
      end
    end
  end
end
