# frozen_string_literal: true

module SecretsManagement
  module CiVariablesMigration
    # Starts a GitLab Duo Developer session that opens a draft merge request, so the jobs that use
    # migrated CI/CD variables read the matching secrets instead.
    #
    # Rails finds the jobs and writes the merge request description, so Duo only edits the jobs.
    class UpdateJobsWithDuoService < ProjectBaseService
      include Gitlab::Routing
      include RunChecks

      FLOW_REFERENCE = 'developer/v1'
      MERGE_REQUEST_TITLE = 'Use migrated GitLab Secrets Manager secrets in CI/CD jobs'
      BRANCH_PREFIX = 'migrate-to-secrets-manager'

      # Job names come from `.gitlab-ci.yml` and its includes and go into the prompt. This keeps out names with
      # Markdown that breaks the prompt. It doesn't stop a name that reads as an instruction: the draft merge
      # request review controls what GitLab Duo changes.
      SAFE_JOB_NAME = %r{\A[\w.:/-]{1,255}\z}

      Migrated = Struct.new(:variable_key, :secret_name, keyword_init: true)

      def initialize(project, current_user, migrated: [], failed_keys: [])
        super(project, current_user)
        @migrated = migrated.map { |item| Migrated.new(**item.to_h.symbolize_keys.slice(:variable_key, :secret_name)) }
        @failed_keys = failed_keys.uniq
      end

      def execute
        reason = access_failure_reason
        return error_response(StartService::FAILURE_MESSAGES.fetch(reason), reason) if reason

        if migrated.empty?
          return error_response(s_('SecretsManagerMigration|No secrets were created'), :no_secrets_created)
        end

        unless available?
          return error_response(
            s_('SecretsManagerMigration|The GitLab Duo Developer flow is not enabled for this project'),
            :flow_not_enabled)
        end

        unless job_references
          return error_response(
            s_('SecretsManagerMigration|Loading the CI/CD configuration took too long. Try again.'),
            :config_timeout)
        end

        return no_updatable_jobs_response if updated_jobs.empty?

        return too_many_jobs_response if goal_too_long?

        result = start_session(developer_flow_consumer)
        return error_response(Array(result.message).first, result.reason) unless result.success?

        ServiceResponse.success(payload: { workflow: result.payload[:workflow], branch: branch_name })
      end

      # @note Checks the flag, GitLab Duo Agent Platform, and an enabled Developer flow the user can run.
      def available?
        return false unless Feature.enabled?(:secrets_manager_ci_variables_migration_phase1, project)
        return false unless ::Ai::DuoWorkflow.duo_agent_platform_available?(project)

        consumer = developer_flow_consumer
        return false unless consumer

        Ability.allowed?(current_user, :execute_ai_catalog_item, consumer.authorization_subject(project: project))
      end
      strong_memoize_attr :available?

      private

      attr_reader :migrated, :failed_keys

      def start_session(consumer)
        ::Ai::Catalog::Flows::ExecuteService.new(
          project: project,
          current_user: current_user,
          params: {
            item_consumer: consumer,
            service_account: service_account_for(consumer),
            execute_workflow: true,
            event_type: 'ci_variables_migration',
            source_type: :ci_variables_migration,
            user_prompt: goal
          }
        ).execute
      end

      def developer_flow_consumer
        ::Ai::Catalog::ItemConsumersFinder.new(current_user, params: {
          project_id: project.id,
          item_type: ::Ai::Catalog::Item::FLOW_TYPE,
          foundational_flow_reference: FLOW_REFERENCE
        }).execute.to_a.find(&:enabled?)
      end
      strong_memoize_attr :developer_flow_consumer

      def service_account_for(consumer)
        ::Ai::Catalog::ItemConsumers::ResolveServiceAccountService.new(container: project, item: consumer.item)
          .execute.payload[:service_account]
      end

      def all_job_references
        JobsUsingVariables.new(project, current_user).for(migrated.map(&:variable_key) + failed_keys)
      end
      strong_memoize_attr :all_job_references

      def job_references
        all_job_references&.transform_values { |jobs| jobs.grep(SAFE_JOB_NAME) }
      end
      strong_memoize_attr :job_references

      # @note The count of jobs of each updatable variable that `SAFE_JOB_NAME` keeps out of the prompt.
      def unsupported_job_counts
        updatable.map(&:variable_key)
          .index_with { |key| all_job_references[key].size - job_references[key].size }
          .select { |_, count| count > 0 }
      end
      strong_memoize_attr :unsupported_job_counts

      def updated_jobs
        updatable.flat_map { |item| job_references[item.variable_key] }.uniq
      end

      # @note A job declares each variable once, so a key migrated for more than one environment scope, or
      #   migrated for one and failed for another, is left for the user.
      def shared_keys
        (migrated.map(&:variable_key) + failed_keys).tally.select { |_, count| count > 1 }.keys
      end
      strong_memoize_attr :shared_keys

      def updatable
        migrated.reject { |item| shared_keys.include?(item.variable_key) }
      end

      def left_out_keys
        (failed_keys + shared_keys).uniq
      end

      def goal_too_long?
        goal.length > ::Ai::DuoWorkflows::Workflow::GOAL_MAX_LENGTH ||
          goal.bytesize > ::Ai::DuoWorkflows::Workflow::GOAL_MAX_BYTESIZE
      end

      def no_updatable_jobs_response
        if shared_keys.any? { |key| all_job_references[key].any? }
          return error_response(
            s_('SecretsManagerMigration|The jobs that use the migrated variables need a secret for each ' \
              'environment scope, so update them by hand'),
            :multiple_environment_scopes)
        end

        if unsupported_job_counts.any?
          return error_response(
            s_('SecretsManagerMigration|The jobs that use the migrated variables have names that GitLab Duo ' \
              "can't use, so update them by hand"),
            :unsupported_job_names)
        end

        error_response(s_('SecretsManagerMigration|No jobs use the migrated variables'), :no_job_references)
      end

      def too_many_jobs_response
        error_response(
          s_('SecretsManagerMigration|Too many jobs use the migrated variables for one GitLab Duo session'),
          :too_many_jobs)
      end

      # @note Generated before the session starts, because the prompt names it.
      def branch_name
        "#{BRANCH_PREFIX}-#{SecureRandom.hex(4)}"
      end
      strong_memoize_attr :branch_name

      def goal
        <<~PROMPT
          CI/CD variables of this project were copied to GitLab Secrets Manager as project secrets.
          Update the CI/CD jobs that use them so each job reads the secret instead, in one draft merge request.

          You never have a variable or secret value. Never ask for one, and never write a value, or a placeholder
          that looks like one, in files, commits, or the merge request. Do not delete or change the CI/CD variables.

          1. Create the branch `#{branch_name}` from `#{project.default_branch}`.
          2. In `#{project.ci_config_path_or_default}`, or the local file it includes that defines the job, add a `secrets:` entry to
             each job below for each variable it uses. Keep the variable name, so the scripts stay unchanged:

             ```yaml
             <job>:
               secrets:
                 <CI/CD variable>:
                   gitlab_secrets_manager:
                     name: <Secret>
                   file: false
             ```

             #{indent(changes_table, 3)}

             Change no other job, and nothing in the scripts. If a job is defined in a file outside this
             repository (another project, a remote URL, or a template), leave it, remove it from the table in the
             description, and add it under "Not included" as "`<CI/CD variable>` (`<job>` is defined outside this
             repository)".
          #{failed_step}
          #{left_out_keys.any? ? 4 : 3}. Commit, push, and open a draft merge request from `#{branch_name}` into
             `#{project.default_branch}`, titled "#{MERGE_REQUEST_TITLE}". Assign @#{current_user.username}.
             Use the description between the `~~~` lines exactly, changed only as step 2 says:

          ~~~markdown
          #{merge_request_description.chomp}
          ~~~
        PROMPT
      end
      strong_memoize_attr :goal

      def failed_step
        return '' if left_out_keys.empty?

        <<~STEP.chomp
          3. Do not add `secrets:` entries for these variables. Their jobs keep reading the CI/CD variables:
          #{left_out_keys.map { |key| "   - `#{key}`" }.join("\n")}
        STEP
      end

      def merge_request_description
        <<~DESCRIPTION
          ## What does this merge request do?

          GitLab Duo opened this draft after you migrated #{pluralize_variables(migrated.size)} to GitLab Secrets Manager. It updates the jobs that use them so each one reads the matching secret instead of the variable.

          ## Changes

          Each job below gets a `secrets:` entry for each migrated variable it uses, in `#{project.ci_config_path_or_default}` or the local file that defines the job. The entry keeps the variable name, so the scripts stay unchanged:

          #{changes_table}

          For example, a job now declares:

          ```yaml
          secrets:
            #{example.variable_key}:
              gitlab_secrets_manager:
                name: #{example.secret_name}
              file: false
          ```
          #{not_included_section}
          ## Before you merge

          - Nothing changes until you approve and merge: this merge request is a draft.
          - Your CI/CD variables were not deleted, so jobs keep working while you review.
          - Run the pipeline on this branch to check that each job reads its secret.
          - After merging, delete the variables once you have verified the secrets.

          ## Links

          - [View all project CI/CD variables](#{project_settings_ci_cd_url(project, anchor: 'js-cicd-variables-settings')})
          - [View all project secrets](#{project_secrets_url(project)})
          - [GitLab Secrets Manager documentation](#{help_page_url('ci/secrets/secrets_manager/_index.md')})
        DESCRIPTION
      end

      def changes_table
        rows = updatable.filter_map do |item|
          jobs = job_references[item.variable_key]
          next if jobs.empty?

          "| `#{item.variable_key}` | `#{item.secret_name}` | #{code_list(jobs)} |"
        end

        ["| CI/CD variable | Secret | Jobs updated |", "| --- | --- | --- |", *rows].join("\n")
      end

      def not_included_section
        return '' if left_out_keys.empty? && unsupported_job_counts.empty?

        "\n## Not included\n\n#{failed_paragraph}#{shared_paragraph}#{unsupported_jobs_paragraph}".chomp
      end

      def failed_paragraph
        keys = failed_keys - shared_keys
        return '' if keys.empty?

        <<~PARAGRAPH
          The secrets for these variables couldn't be created, so their jobs keep reading the CI/CD variables:

          #{not_included_items(keys)}

          Create the missing secrets in [GitLab Secrets Manager](#{project_secrets_url(project)}) to migrate these jobs too.

        PARAGRAPH
      end

      def shared_paragraph
        return '' if shared_keys.empty?

        <<~PARAGRAPH
          These variables were migrated for more than one environment scope, or migrated for one scope and not created for another. A job can read only one secret for each variable, so their jobs keep reading the CI/CD variables:

          #{not_included_items(shared_keys)}

          Create any missing secret, then add the secret for each job's environment to these jobs by hand.

        PARAGRAPH
      end

      def unsupported_jobs_paragraph
        return '' if unsupported_job_counts.empty?

        <<~PARAGRAPH
          GitLab Duo can't use some job names, so these jobs keep reading the CI/CD variables:

          #{unsupported_job_counts.map { |key, count| "- `#{key}` (#{pluralize_jobs(count)})" }.join("\n")}

          Add the secret to these jobs by hand.

        PARAGRAPH
      end

      # @note Jobs that `SAFE_JOB_NAME` keeps out of the prompt show as a count, without their names.
      def not_included_items(keys)
        keys.map do |key|
          jobs = job_references[key]
          unsupported = all_job_references[key].size - jobs.size
          used_in = [code_list(jobs).presence].compact
          used_in << pluralize_jobs(unsupported, jobs.any? ? 'other job' : 'job') if unsupported > 0

          used_in.any? ? "- `#{key}` (used in #{used_in.join(' and ')})" : "- `#{key}`"
        end.join("\n")
      end

      # @note Code spans keep a job name from rendering as a link in the merge request.
      def code_list(names)
        names.map { |name| "`#{name}`" }.join(', ')
      end

      def error_response(message, reason)
        ServiceResponse.error(message: message, reason: reason)
      end

      def example
        updatable.find { |item| job_references[item.variable_key].any? }
      end

      def pluralize_variables(count)
        count == 1 ? '1 CI/CD variable' : "#{count} CI/CD variables"
      end

      def pluralize_jobs(count, noun = 'job')
        count == 1 ? "1 #{noun}" : "#{count} #{noun}s"
      end

      def indent(text, spaces)
        text.gsub("\n", "\n#{' ' * spaces}")
      end
    end
  end
end
