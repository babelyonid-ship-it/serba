# frozen_string_literal: true

module SecretsManagement
  module CiVariablesMigration
    # Creates the secret for the next waiting item of a run, after checking that the run can go on.
    class ProcessNextItemService < ProjectBaseService
      include RunChecks
      include SecretsManagement::ErrorMapping

      # Each OpenBao call gets its own timeout, so a stalled call fails the item in seconds instead of 30.
      OPENBAO_TIMEOUT_SECONDS = 5

      CREATE_FAILURE_REASONS = %i[secret_operation_in_progress secret_exists secrets_manager_inactive].freeze

      def initialize(run, update_job_references: false, session_item_ids: nil)
        @run = run
        @update_job_references = update_job_references
        @session_item_ids = session_item_ids
        super(run.namespace.project, run.user)
      end

      # @note The payload's `more_items` is true when another job must run.
      def execute
        unless run.running? && Feature.enabled?(:secrets_manager_ci_variables_migration_phase1, project)
          return ServiceResponse.success(payload: { item_id: nil, more_items: false })
        end

        item, close_reason = claim_item(run_failure_reason)
        create_secret_for(item) if item

        more_items, finished = finish_unless_waiting
        update_jobs_with_duo(close_reason) if (finished || close_reason) && update_job_references

        ServiceResponse.success(payload: { item_id: item&.id, more_items: more_items })
      end

      private

      attr_reader :run, :update_job_references, :session_item_ids

      def run_failure_reason
        reason = access_failure_reason
        return reason if reason

        # `for!` raises on a lookup error, so Sidekiq retries instead of the fail-closed `for` ending the run.
        # The checks after it reuse its answer from the request store.
        Entitlement.for!(entitlement_root_namespace, user: current_user, cache_ttl: Entitlement::JOB_PICKUP_CACHE_TTL)
        write_failure_reason(entitlement_cache_ttl: Entitlement::JOB_PICKUP_CACHE_TTL)
      end

      # @note Returns the claimed item, and the reason when this job closed the run.
      def claim_item(failure_reason)
        run.with_lock do
          next unless run.running?

          # Only one job runs per run, so an item left `creating` belongs to a job that died.
          run.interrupt_creating_items!

          if failure_reason
            run.close!(failure_reason: failure_reason)
            next [nil, failure_reason]
          end

          [run.claim_next_item!, nil]
        end
      end

      def create_secret_for(item)
        variable = project.variables.find_by_id(item.variable_id)
        return fail_item(item, :variable_changed) unless variable && unchanged?(item, variable)

        response = create_secret(item, variable)
        return item.update!(state: :created, failure_reason: nil) if response.success?

        fail_item(item, CREATE_FAILURE_REASONS.include?(response.reason) ? response.reason : :create_failed)
      rescue SecretsManagerClient::ServiceUnavailableError, SecretsManagerClient::ConnectionError
        fail_item(item, :openbao_unavailable)
      rescue SecretsManagerClient::ApiError, SecretsManagerClient::AuthenticationError => e
        return fail_item(item, :access_lost) if e.is_a?(SecretsManagerClient::ApiError) && permission_error?(e.message)

        Gitlab::ErrorTracking.track_exception(redacted_exception(e), project_id: project.id, item_id: item.id)
        fail_item(item, :create_failed)
      rescue StandardError => e
        Gitlab::ErrorTracking.track_exception(class_only_exception(e), project_id: project.id, item_id: item.id)
        fail_item(item, :create_failed)
      end

      # @note The scope check also catches a scope changed to a wildcard, and the branch check a protected branch
      #   removed since the start. A changed protected flag keeps the branch chosen at start.
      def unchanged?(item, variable)
        variable.key == item.variable_key &&
          variable.environment_scope == item.variable_environment_scope &&
          Analysis.new(project, current_user).branch_allowed?(item.secret_branch) &&
          value_migratable?(variable)
      end

      # @note Not logged or tracked on error, because the error message could quote the value.
      # @note The same check as VariableScanService, so the list and the run agree. Any `$` or `%` counts, because a
      #   job also turns an escaped `$$` into `$`.
      def value_migratable?(variable)
        value = variable.value
        variable.raw? || !ExpandVariables.possible_var_reference?(value)
      rescue StandardError
        false
      end

      # @note Other errors can quote the value, so only the class is tracked.
      def class_only_exception(error)
        StandardError.new(error.class.name).tap { |tracked| tracked.set_backtrace(error.backtrace) }
      end

      def create_secret(item, variable)
        ProjectSecrets::CreateService.new(project, current_user, openbao_timeout: OPENBAO_TIMEOUT_SECONDS).execute(
          name: item.secret_name,
          value: variable.value,
          environment: item.variable_environment_scope,
          branch: item.secret_branch,
          description: variable.description.presence || variable.key,
          migrated_from_variable_id: variable.id
        )
      end

      def fail_item(item, reason)
        item.update!(state: :failed, failure_reason: reason)
      end

      # @note Returns whether another job must run, and whether this job finished the run.
      def finish_unless_waiting
        run.with_lock do
          next [false, false] unless run.running?
          next [true, false] if run.waiting_items?

          run.finished!
          [false, true]
        end
      end

      # @note Runs once, in the job that finished or closed the run. A closed run's session is recorded with the
      #   close reason and not started, so the user can start it again for the secrets created before the close.
      #   A retry's session also gets the run's other items of each retried variable, so a variable migrated for
      #   more than one environment scope stays shared.
      def update_jobs_with_duo(close_reason)
        items = run.items.order_by_id_asc.to_a
        if session_item_ids
          keys = items.filter_map { |item| item.variable_key if session_item_ids.include?(item.id) }
          items = items.select { |item| keys.include?(item.variable_key) }
        end

        migrated = items.select { |item| item.state == 'created' }
          .map { |item| { variable_key: item.variable_key, secret_name: item.secret_name } }
        failed_keys = items.reject { |item| item.state == 'created' }.map(&:variable_key)

        session = start_duo_session(migrated, failed_keys, close_reason)
        DuoSessions.new(run).add(session, migrated: migrated, failed_keys: failed_keys)
      end

      # @note The run is already finished, so a raise would lose the session: it's recorded as not started instead.
      def start_duo_session(migrated, failed_keys, close_reason)
        if close_reason
          message = StartService::FAILURE_MESSAGES.fetch(close_reason)
          return ServiceResponse.error(message: message, reason: close_reason)
        end

        UpdateJobsWithDuoService.new(project, current_user, migrated: migrated, failed_keys: failed_keys).execute
      rescue StandardError => e
        Gitlab::ErrorTracking.track_exception(e, project_id: project.id, run_id: run.id)
        ServiceResponse.error(message: s_('SecretsManagerMigration|GitLab Duo could not start'))
      end
    end
  end
end
