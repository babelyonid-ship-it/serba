# frozen_string_literal: true

module Sbom
  class SyncProjectArchivedStatusWorker
    include ApplicationWorker

    feature_category :dependency_management

    # A rescheduled job records a replica's WAL location, so it must read the archived state on the primary.
    data_consistency :always # rubocop:disable SidekiqLoadBalancing/WorkerDataConsistency -- see the comment above
    idempotent!
    # A job queued while another runs for the same project reruns after it, so the newest archive state wins.
    # The TTL starts at enqueue, so it covers the wait behind the concurrency limit plus the longest run, with margin.
    deduplicate :until_executed, if_deduplicated: :reschedule_once, ttl: 3.hours
    concurrency_limit -> { 25 }
    defer_on_database_health_signal :gitlab_sec, [:sbom_occurrences], 1.minute

    def perform(project_id)
      ::Sbom::SyncArchivedStatusService.new(project_id).execute
    end
  end
end
