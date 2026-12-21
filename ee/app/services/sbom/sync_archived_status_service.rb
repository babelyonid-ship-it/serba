# frozen_string_literal: true

module Sbom
  class SyncArchivedStatusService
    include Gitlab::Utils::StrongMemoize
    include Gitlab::ExclusiveLeaseHelpers

    BATCH_SIZE = 100

    # Typical job finishes in a few seconds
    LEASE_TTL = 1.minute

    # This may be waiting on an SBoM ingestion job.
    # 10 retries at 6 seconds each will allow 95% of jobs to acquire a lease
    # without raising FailedToObtainLockError. When waiting for exceptionally long jobs,
    # we'll allow the job to raise and be retried by sidekiq.
    LEASE_TRY_AFTER = 6.seconds

    def initialize(project_id)
      @project_id = project_id
    end

    def execute
      return unless project

      in_lock(lease_key, ttl: LEASE_TTL, sleep_sec: LEASE_TRY_AFTER) { update_archived_status }
    end

    private

    attr_reader :project_id

    # @note Updates and reindexes only the occurrences whose value differs, batch by batch, so a rerun that
    #   changes nothing stays cheap and an interrupted run leaves at most one batch unindexed. Filters each batch
    #   rather than the whole scope, because no `project_id` index covers `archived`.
    def update_archived_status
      archived = project.self_or_ancestors_archived?

      project.sbom_occurrences.each_batch(of: BATCH_SIZE) do |batch|
        changed = batch.with_archived_other_than(archived)
        # Read before the update, because the filter no longer matches the rows afterwards.
        occurrence_ids = changed.pluck_primary_key
        next if occurrence_ids.empty?

        changed.update_all(archived: archived)

        reindex_occurrence_refs(occurrence_ids) if reindex_refs?
      end
    end

    def reindex_refs?
      ::Search::Elastic::SbomOccurrenceRefIndexHelper.indexing_allowed?
    end
    strong_memoize_attr :reindex_refs?

    def reindex_occurrence_refs(occurrence_ids)
      ::Sbom::OccurrenceRef.by_occurrence(occurrence_ids).each_batch(of: BATCH_SIZE) do |batch|
        ::Sbom::BulkEsOperationService.new(batch).execute
      end
    end

    def project
      Project.find_by_id(project_id)
    end
    strong_memoize_attr :project

    def lease_key
      Sbom::Ingestion.project_lease_key(project_id)
    end
  end
end
