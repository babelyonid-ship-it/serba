# frozen_string_literal: true

module Vulnerabilities
  # Re-indexes the vulnerabilities linked to an ASCP component into Elasticsearch, so their
  # `ascp_security_context` field picks up a security context created after they were linked.
  class ReindexAscpComponentVulnerabilitiesWorker
    include ApplicationWorker

    BATCH_SIZE = 50
    MAX_RUNTIME = 3.minutes

    idempotent!
    deduplicate :until_executing
    urgency :low
    data_consistency :sticky
    concurrency_limit -> { 200 }
    defer_on_database_health_signal :gitlab_sec,
      [:vulnerability_finding_ascp_component_links, :vulnerability_reads], 1.minute
    feature_category :vulnerability_management

    def perform(component_id, start_id = nil)
      return unless ::Search::Elastic::VulnerabilityIndexHelper.indexing_allowed?

      component = Security::Ascp::Component.find_by_id(component_id)
      return unless component

      runtime_limiter = Gitlab::Metrics::RuntimeLimiter.new(MAX_RUNTIME)
      links = component.vulnerability_finding_ascp_component_links
      batches_processed = 0
      continuation_enqueued = false

      # Keyset pagination: one query per batch, and `start_id` doubles as the continuation cursor.
      loop do
        rows = links.id_not_before(start_id).pluck_id_and_vulnerability_id(BATCH_SIZE)
        break if rows.empty?

        vulnerability_ids = rows.filter_map(&:last)
        Vulnerabilities::EsHelper.sync_elasticsearch(vulnerability_ids) if vulnerability_ids.any?

        start_id = rows.last.first + 1
        batches_processed += 1

        # A short batch is the last one, so a continuation is only enqueued when links may remain.
        break if rows.size < BATCH_SIZE
        next unless runtime_limiter.over_time?

        self.class.perform_async(component_id, start_id)
        continuation_enqueued = true
        break
      end

      log_extra_metadata_on_done(:batches_processed, batches_processed)
      log_extra_metadata_on_done(:continuation_enqueued, continuation_enqueued)
    end
  end
end
