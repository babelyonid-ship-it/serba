# frozen_string_literal: true

module Vulnerabilities
  # Ingest archived events to enqueue updating of denormalized column.
  # Check for vulnerability records to avoid redundant job queueing.

  class ProcessArchivedEventsWorker
    include Gitlab::EventStore::Subscriber

    idempotent!
    deduplicate :until_executing, including_scheduled: true
    data_consistency :sticky

    feature_category :vulnerability_management

    def handle_event(event)
      project_id = event.data[:project_id]
      records = Vulnerabilities::ProjectIdsWithRecords.for_project_ids([project_id])

      # Reads go through their worker to share its deduplication key with group-archive jobs for the same project,
      # so the newest archive state wins.
      if records.reads_ids.include?(project_id)
        Vulnerabilities::UpdateArchivedAttributeOfVulnerabilityReadsWorker.perform_async(project_id)
      end

      return unless records.statistics_ids.include?(project_id)

      # Inline, not a worker: the namespace recalculation reads vulnerability_statistics, so it runs only after
      # they are updated.
      Vulnerabilities::UpdateArchivedOfVulnerabilityStatisticsService.execute(project_id)
      handle_namespace_records(event.data[:namespace_id])
    end

    private

    def handle_namespace_records(namespace_id)
      group = Group.find_by_id(namespace_id)
      return unless group

      NamespaceStatistics::RecalculateService.execute(group)
    end
  end
end
