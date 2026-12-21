# frozen_string_literal: true

module SecretsManagement
  module CiVariablesMigration
    # Starts a run that migrates the selected CI/CD variables to secrets in the background.
    class StartService < ProjectBaseService
      include RunChecks

      FAILURE_MESSAGES = {
        project_inactive: 'Project is archived or pending deletion',
        access_lost: 'You are not allowed to migrate CI/CD variables to secrets',
        secrets_manager_inactive: 'Secrets manager is not active',
        entitlement_blocked: 'Secrets Manager does not allow writes'
      }.freeze

      # @note `rows` has one hash per variable: `variable_id` (Integer), `secret_name`, and `branch`, which defaults
      #   to the variable's default branch.
      def execute(rows, update_job_references: false)
        error = run_failure_response
        return error if error
        return run_in_progress_error if in_progress?(Run.for_namespace(project.project_namespace))
        return invalid_variables_response if rows.empty?

        response = analysis.candidates
        return response if response.error?

        selection = selection_for(rows, response.payload[:variables])
        return invalid_variables_response unless selection

        secret_names = response.payload[:secret_names]
        return invalid_secret_names_response unless valid_secret_names?(selection.map(&:last), secret_names)
        return secrets_limit_exceeded_response if over_secrets_limit?(rows.size)

        run = create_run(selection)
        return run_in_progress_error unless run

        RunWorker.perform_async(run.id, { 'update_job_references' => update_job_references })
        ServiceResponse.success(payload: { run: run })
      end

      private

      # @note `Analysis#allowed?` adds OpenBao's create capability, the check that also gates the list.
      def run_failure_response
        reason = access_failure_reason || write_failure_reason || (:access_lost unless analysis.allowed?)
        ServiceResponse.error(message: FAILURE_MESSAGES.fetch(reason), reason: reason) if reason
      end

      # @note A stale run's jobs died, so it doesn't block a new start.
      def in_progress?(run)
        run&.running? && !run.stale?
      end

      def analysis
        Analysis.new(project, current_user)
      end
      strong_memoize_attr :analysis

      # @param candidates [ActiveRecord::Relation<Ci::Variable>] the variables the list offers
      # @return [Array<Array(Ci::Variable, String, String)>, nil] each row's variable, branch, and secret name; nil
      #   when a variable isn't offered, is selected twice, or has a branch that `Analysis#branch_allowed?` rejects
      def selection_for(rows, candidates)
        # Only the columns the items need, so the encrypted values aren't loaded.
        variables = candidates.id_in(rows.map { |row| row.fetch(:variable_id) })
          .select(:id, :key, :environment_scope, :variable_type, :protected).index_by(&:id)
        return unless variables.size == rows.size

        selection = rows.map do |row|
          variable = variables.fetch(row[:variable_id])
          [variable, row[:branch].presence || analysis.default_branch_option(variable), row[:secret_name]]
        end
        selection if selection.all? { |_, branch, _| analysis.branch_allowed?(branch) }
      end

      def valid_secret_names?(names, existing_names)
        return false unless names.uniq.size == names.size && !names.intersect?(existing_names)

        names.all? { |name| BaseSecret::SECRET_NAME_FORMAT.match?(name) && name.length <= BaseSecret::NAME_MAX_LENGTH }
      end

      def over_secrets_limit?(count)
        remaining = analysis.remaining_secrets
        remaining.present? && count > remaining
      end

      # @return [Run, nil] nil when another run started at the same time
      def create_run(selection)
        namespace = project.project_namespace

        Run.transaction do
          previous_run = Run.for_namespace(namespace)&.lock!
          next if in_progress?(previous_run)

          previous_run&.delete
          run = Run.create!(namespace: namespace, user: current_user, state: :running)
          Item.insert_all(selection.map { |row| item_attributes(run, *row) })
          run
        end
      rescue ActiveRecord::RecordNotUnique, ActiveRecord::RecordNotFound
        # Another start deleted the previous run, or saved its own, after the lookup.
        nil
      end

      def item_attributes(run, variable, branch, secret_name)
        {
          run_id: run.id,
          namespace_id: run.namespace_id,
          variable_id: variable.id,
          variable_key: variable.key,
          variable_environment_scope: variable.environment_scope,
          variable_type: variable.variable_type,
          secret_name: secret_name,
          secret_branch: branch
        }
      end

      def run_in_progress_error
        ServiceResponse.error(message: 'A migration is already running', reason: :run_in_progress)
      end

      def invalid_variables_response
        ServiceResponse.error(
          message: 'Some selected CI/CD variables changed or can no longer be migrated. Refresh and try again.',
          reason: :invalid_variables)
      end

      def invalid_secret_names_response
        ServiceResponse.error(
          message: 'Some secret names are invalid or already in use. Use unique names of up to ' \
            "#{BaseSecret::NAME_MAX_LENGTH} letters, digits, and underscores.",
          reason: :invalid_secret_names)
      end

      def secrets_limit_exceeded_response
        ServiceResponse.error(message: 'The selection is larger than the number of secrets the project can add',
          reason: :secrets_limit_exceeded)
      end
    end
  end
end
