# frozen_string_literal: true

module Vulnerabilities
  class ProcessTransferEventsWorker
    include Gitlab::EventStore::Subscriber

    # Each id batch goes to ProjectIdsWithRecords as one IN list on main and two unnest arrays on sec.
    # The query plans were checked at 100 ids, so they need checking again before this goes up.
    BATCH_SIZE = 100

    idempotent!
    deduplicate :until_executing, including_scheduled: true
    data_consistency :always

    feature_category :vulnerability_management
    concurrency_limit -> { 10 }

    def handle_event(event)
      each_project_id_batch(event) do |project_ids|
        reads_projects, statistics_projects = projects_with_records(project_ids)

        bulk_schedule_vulnerability_reads_worker(reads_projects)
        bulk_schedule_vulnerability_statistics_worker(statistics_projects)
      end

      nil
    end

    private

    # @note The first array holds the projects with reads to update, the second those with statistics to update.
    def projects_with_records(project_ids)
      records = Vulnerabilities::ProjectIdsWithRecords.for_project_ids(project_ids)
      projects = Project.id_in(records.reads_ids | records.statistics_ids).with_route.to_a

      [projects.select { |project| records.reads_ids.include?(project.id) },
        projects.select { |project| records.statistics_ids.include?(project.id) }]
    end

    def bulk_schedule_vulnerability_reads_worker(projects)
      return if projects.empty?

      Vulnerabilities::UpdateNamespaceIdsOfVulnerabilityReadsWorker.bulk_perform_async_with_contexts(
        projects,
        arguments_proc: ->(project) { project.id },
        context_proc: ->(project) { { project: project } }
      )
    end

    def bulk_schedule_vulnerability_statistics_worker(projects)
      return if projects.empty?

      Vulnerabilities::UpdateTraversalIdsOfVulnerabilityStatisticWorker.bulk_perform_async_with_contexts(
        projects,
        arguments_proc: ->(project) { project.id },
        context_proc: ->(project) { { project: project } }
      )
    end

    # @yieldparam project_ids [Array<Integer>]
    def each_project_id_batch(event, &block)
      case event
      when ::Projects::ProjectTransferedEvent
        yield [event.data[:project_id]]
      when ::Groups::GroupTransferedEvent
        group = Group.find_by_id(event.data[:group_id])
        return unless group

        Gitlab::Database::NamespaceProjectIdsEachBatch
          .new(group_id: group.id, batch_size: BATCH_SIZE)
          .each_batch(&block)
      end

      nil
    end
  end
end
