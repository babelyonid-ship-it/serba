# frozen_string_literal: true

module Govern
  module PolicyEngine
    # The project.after_create and project.after_transfer triggers. A project that
    # was just created, or that arrived by transfer, gets compliant defaults
    # written onto it by the policies authored against the matching trigger.
    class ProjectReconciliationWorker
      include Gitlab::EventStore::Subscriber

      # Keeps the default retries: nothing evaluates these triggers again later,
      # so a project missed during a long outage would stay unevaluated.
      idempotent!
      data_consistency :sticky
      feature_category :security_policy_management
      urgency :low
      concurrency_limit -> { 100 }
      defer_on_database_health_signal :gitlab_sec, [:govern_policy_evaluations, :govern_policy_enforcements],
        1.minute

      TRIGGERS = {
        'Projects::ProjectCreatedEvent' => ::Gitlab::PolicyStore::Triggers::PROJECT_CREATED,
        'Projects::ProjectTransferedEvent' => ::Gitlab::PolicyStore::Triggers::PROJECT_TRANSFERRED
      }.freeze

      def handle_event(event)
        return unless ::Feature.enabled?(:policy_store_project_reconciliation, :instance)

        project = Project.find_by_id(event.data[:project_id])
        return unless project

        ProjectReconciliationService.new(project: project, trigger: TRIGGERS.fetch(event.class.name)).execute
      end
    end
  end
end
