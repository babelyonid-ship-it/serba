# frozen_string_literal: true

module Vulnerabilities
  class ProcessGroupArchivedEventsWorker
    include Gitlab::EventStore::Subscriber
    include Gitlab::Utils::StrongMemoize

    idempotent!
    deduplicate :until_executing, including_scheduled: true
    data_consistency :always

    feature_category :vulnerability_management

    BATCH_SIZE = 100

    # Queues the archived attribute updates for the projects with vulnerability records in the archived or
    # unarchived group's subtree.
    #
    # @param event [Namespaces::Groups::GroupArchivedEvent]
    # @return [void]
    def handle_event(event)
      return unless event.data[:group_id]

      namespace_id = event.data[:group_id]
      batch_statistics_jobs = batch_statistics_jobs?(namespace_id)

      Gitlab::Database::NamespaceProjectIdsEachBatch
        .new(group_id: namespace_id, batch_size: BATCH_SIZE)
        .each_batch do |project_ids|
          reads_projects, statistics_projects = projects_with_records(project_ids)

          bulk_schedule_vulnerability_reads_worker(reads_projects)

          if batch_statistics_jobs
            schedule_vulnerability_statistics_worker_for_batch(statistics_projects, namespace_id)
          else
            bulk_schedule_vulnerability_statistics_worker(statistics_projects)
          end
        end

      NamespaceStatistics::RecalculateNamespaceStatisticsWorker.perform_in(6.hours, namespace_id)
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

    # Checks the batching feature flag on the archived group. Old Sidekiq nodes run a list of ids as one project,
    # so it goes on only after the deploy finishes.
    #
    # @param group_id [Integer]
    # @return [Boolean]
    def batch_statistics_jobs?(group_id)
      Feature.enabled?(:batch_group_archive_vulnerability_statistics_jobs, Group.actor_from_id(group_id))
    end

    # The filter can leave a batch empty, which queues nothing. The group context keeps the batched job
    # findable by root namespace, as the per-project jobs are.
    #
    # @param projects [Array<Project>]
    # @param group_id [Integer]
    # @return [void]
    def schedule_vulnerability_statistics_worker_for_batch(projects, group_id)
      project_ids = projects.map(&:id)
      return if project_ids.empty?

      with_context(namespace: archived_group(group_id)) do
        Vulnerabilities::UpdateArchivedAttributeOfVulnerabilityStatisticsWorker.perform_async(project_ids)
      end
    end

    # @param group_id [Integer]
    # @return [Group, nil]
    def archived_group(group_id)
      strong_memoize(:archived_group) { Group.find_by_id(group_id) }
    end

    def bulk_schedule_vulnerability_reads_worker(projects)
      Vulnerabilities::UpdateArchivedAttributeOfVulnerabilityReadsWorker
        .bulk_perform_async_with_contexts(
          projects,
          arguments_proc: ->(project) { project.id },
          context_proc: ->(project) { { project: project } }
        )
    end

    def bulk_schedule_vulnerability_statistics_worker(projects)
      Vulnerabilities::UpdateArchivedAttributeOfVulnerabilityStatisticsWorker
        .bulk_perform_async_with_contexts(
          projects,
          arguments_proc: ->(project) { project.id },
          context_proc: ->(project) { { project: project } }
        )
    end
  end
end
