# frozen_string_literal: true

module SecretsManagement
  module CiVariablesMigration
    # Creates one secret per job and queues the next job, so the creates of one run never overlap.
    class RunWorker
      include ApplicationWorker

      data_consistency :sticky

      feature_category :secrets_management
      urgency :low
      worker_has_external_dependencies!
      idempotent!
      concurrency_limit -> { 100 }
      defer_on_database_health_signal :gitlab_main_org,
        [:secrets_manager_variable_migration_runs, :secrets_manager_variable_migration_items], 1.minute

      def perform(run_id, params = {})
        run = Run.find_by_id(run_id)
        return unless run

        response = ProcessNextItemService.new(run,
          update_job_references: params.fetch('update_job_references', false),
          session_item_ids: params['session_item_ids']).execute
        log_extra_metadata_on_done(:item_id, response.payload[:item_id])

        self.class.perform_async(run_id, params) if response.payload[:more_items]
      end
    end
  end
end
