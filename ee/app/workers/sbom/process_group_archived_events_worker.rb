# frozen_string_literal: true

module Sbom
  class ProcessGroupArchivedEventsWorker
    include Gitlab::EventStore::Subscriber

    idempotent!
    deduplicate :until_executing, including_scheduled: true
    data_consistency :always

    feature_category :dependency_management

    BATCH_SIZE = 100

    def handle_event(event)
      group_id = event.data[:group_id]

      if Feature.enabled?(:sync_sbom_archived_status_per_project, Group.actor_from_id(event.data[:root_namespace_id]))
        schedule_project_syncs(group_id)
      else
        ::Sbom::SyncGroupArchivedStatusService.new(group_id).execute
      end
    end

    private

    # @note Each project job reads the archived state when it runs, so the same jobs cover archiving and
    #   unarchiving.
    def schedule_project_syncs(group_id)
      cursor = { current_id: group_id, depth: [group_id] }
      namespaces = Gitlab::Database::NamespaceEachBatch.new(namespace_class: Group, cursor: cursor)

      namespaces.each_batch(of: BATCH_SIZE) do |namespace_ids|
        Project.in_namespace(namespace_ids).each_batch(of: BATCH_SIZE) do |projects|
          project_ids = ::Sbom::Occurrence.project_ids_with_occurrences(projects.pluck_primary_key)
          next if project_ids.empty?

          bulk_schedule_project_syncs(Project.id_in(project_ids).with_route)
        end
      end
    end

    def bulk_schedule_project_syncs(projects)
      ::Sbom::SyncProjectArchivedStatusWorker.bulk_perform_async_with_contexts(
        projects,
        arguments_proc: ->(project) { project.id },
        context_proc: ->(project) { { project: project } }
      )
    end
  end
end
