# frozen_string_literal: true

module SecretsManagement
  module CiVariablesMigration
    # Creates the secrets of failed items of the project's run again, in the background, keeping the run's other
    # items as they are.
    class RetryService < ProjectBaseService
      include RunChecks

      def initialize(project, user, item_ids:, update_job_references: false)
        super(project, user)
        @item_ids = item_ids.uniq
        @update_job_references = update_job_references
      end

      def execute
        reason = access_failure_reason || write_failure_reason || (:access_lost unless analysis.allowed?)
        return error(StartService::FAILURE_MESSAGES.fetch(reason), reason) if reason

        run = Run.for_namespace(project.project_namespace)
        return invalid_items_response unless run && item_ids.any?
        return secrets_limit_exceeded_response if over_secrets_limit?(item_ids.size)

        retried = retry_items(run)
        return retried if retried.is_a?(ServiceResponse)

        RunWorker.perform_async(run.id,
          { 'update_job_references' => update_job_references, 'session_item_ids' => item_ids })
        ServiceResponse.success(payload: { run: run })
      end

      private

      attr_reader :item_ids, :update_job_references

      def retry_items(run)
        run.with_lock do
          next error('A migration is already running', :run_in_progress) if run.running? && !run.stale?
          next invalid_items_response unless run.retry_failed_items!(item_ids)

          # The retrying user now owns the run, so its secrets and GitLab Duo session act as them.
          run.update!(user: current_user, state: :running)
        end
      rescue ActiveRecord::RecordNotFound
        invalid_items_response
      end

      # @note `Analysis#allowed?` adds OpenBao's create capability, as `StartService` checks.
      def analysis
        Analysis.new(project, current_user)
      end
      strong_memoize_attr :analysis

      def over_secrets_limit?(count)
        remaining = analysis.remaining_secrets
        remaining.present? && count > remaining
      end

      def secrets_limit_exceeded_response
        error('The selection is larger than the number of secrets the project can add', :secrets_limit_exceeded)
      end

      def invalid_items_response
        error('Some selected secrets are gone or did not fail. Refresh and try again.', :invalid_items)
      end

      def error(message, reason)
        ServiceResponse.error(message: message, reason: reason)
      end
    end
  end
end
