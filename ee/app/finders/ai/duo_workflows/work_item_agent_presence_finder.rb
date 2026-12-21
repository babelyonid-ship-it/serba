# frozen_string_literal: true

module Ai
  module DuoWorkflows
    # Finds the session that created each work item, for the GraphQL `WorkItem.agentPresence` field and the
    # REST `agent_presence` feature. Returns a loaded relation of sessions, one row per work item a session
    # created, with the work item's id in `presence_work_item_id`. Work items no session created have no row.
    class WorkItemAgentPresenceFinder
      def initialize(current_user, work_item_ids)
        @current_user = current_user
        @work_item_ids = work_item_ids
      end

      def execute
        # The first `created` link wins; `source` links are the work item a session started from, not attribution.
        workflows = WorkflowWorkItem
          .workflows_for_first_created_links(work_item_ids)
          .with_preloaded_associations
          .load

        records = workflows.records

        # `sourceLink` and `userPermissions.readDuoWorkflow` evaluate the session policy per session container.
        share_policy_subjects(records)
        projects = records.filter_map(&:project).uniq
        ActiveRecord::Associations::Preloader.new(records: projects, associations: { namespace: :route }).call
        # The project policy resolves the cascading Duo setting with one ancestor query per project.
        ::Preloaders::Projects::CascadingSettingPreloader.new(projects, :duo_features_enabled).execute
        WorkflowPolicyPreloader.new(records, current_user).execute

        workflows
      end

      private

      attr_reader :current_user, :work_item_ids

      def share_policy_subjects(workflows)
        # DeclarativePolicy keeps one policy per container for the request, bound to the instance that first
        # reached it (here, the one that authorized the work item). The preload has to land on that instance.
        workflows.each do |workflow|
          workflow.project = ::Ability.policy_for(current_user, workflow.project).subject if workflow.project
          workflow.namespace = ::Ability.policy_for(current_user, workflow.namespace).subject if workflow.namespace
        end
      end
    end
  end
end
