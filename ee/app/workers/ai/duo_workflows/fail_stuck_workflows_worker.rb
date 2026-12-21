# frozen_string_literal: true

module Ai
  module DuoWorkflows
    class FailStuckWorkflowsWorker
      include ::ApplicationWorker
      include ::CronjobQueue

      idempotent!
      worker_resource_boundary :cpu
      urgency :low
      feature_category :duo_agent_platform
      data_consistency :sticky

      # Every run updates stuck rows in duo_workflows_workflows, so back off while that table is under pressure.
      defer_on_database_health_signal :gitlab_main_org, [:duo_workflows_workflows], 1.minute

      def perform
        # The cron job has no organization context; events and logs need each session's.
        ::Ai::DuoWorkflows::CleanStuckWorkflowsService.new.execute do |workflow, clean|
          with_context(organization: workflow.organization) { clean.call }
        end
      end
    end
  end
end
