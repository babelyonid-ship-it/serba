# frozen_string_literal: true

module Mutations
  module SecretsManagement
    module CiVariablesMigration
      # Starts a migration, or retries its failed items. Each subclass declares its own token permissions, because
      # a migration that GitLab Duo follows up also needs the permission to start GitLab Duo sessions.
      class BaseStart < BaseMutation # rubocop:disable GraphQL/GraphqlName -- abstract base; subclasses declare their own
        include ResolvesProject
        include ::SecretsManagement::MutationErrorHandling
        include ::SecretsManagement::RequiresActiveNamespace
        include ::SecretsManagement::EnforcesWriteEntitlement

        enforces_write_entitlement_for :run, find_by: :project_path

        authorize :read_variable, :create_project_secrets

        argument :project_path, GraphQL::Types::ID,
          required: true,
          description: 'Project of the CI/CD variables.'

        argument :variables, [Types::SecretsManagement::CiVariablesSecretsMigrationVariableInputType],
          required: true,
          validates: { length: { maximum: Types::BaseArgument::MAX_ARRAY_SIZE } },
          description: "CI/CD variables to migrate (maximum is #{Types::BaseArgument::MAX_ARRAY_SIZE})."

        argument :retry_item_ids, [::Types::GlobalIDType[::SecretsManagement::CiVariablesMigration::Item]],
          required: false,
          default_value: [],
          experiment: { milestone: '19.7' },
          validates: { allow_null: false, length: { maximum: Types::BaseArgument::MAX_ARRAY_SIZE } },
          description: 'Failed items of the current migration to create again (maximum is ' \
            "#{Types::BaseArgument::MAX_ARRAY_SIZE}). Keeps the migration and its other items instead of replacing " \
            'it. Use with an empty `variables`.'

        field :run, Types::SecretsManagement::CiVariablesSecretsMigrationRunType,
          null: true,
          description: 'Migration that started.'

        field :error_reason, Types::SecretsManagement::CiVariablesSecretsMigrationStartErrorReasonEnum,
          null: true,
          description: 'Reason the migration did not start. Null when it started. A denial by the subscription ' \
            'sets `reason` instead.'

        private

        def start(project_path:, variables:, retry_item_ids:, update_job_references:)
          project = authorized_find!(project_path: project_path)
          raise_if_namespace_inactive!(project)
          flag_enabled = Feature.enabled?(:secrets_manager_ci_variables_migration_phase1, project)
          raise_resource_not_available_error! unless flag_enabled

          return retry_items(project, retry_item_ids, variables, update_job_references) if retry_item_ids.any?

          rows = variables.map do |variable|
            {
              variable_id: variable.variable_id.model_id.to_i,
              secret_name: variable.secret_name,
              branch: variable.branch
            }
          end

          response_for(::SecretsManagement::CiVariablesMigration::StartService.new(project, current_user)
            .execute(rows, update_job_references: update_job_references))
        end

        def retry_items(project, item_ids, variables, update_job_references)
          raise Gitlab::Graphql::Errors::ArgumentError, 'Use an empty `variables` to retry items' if variables.any?

          response_for(::SecretsManagement::CiVariablesMigration::RetryService.new(project, current_user,
            item_ids: item_ids.map { |id| id.model_id.to_i }, update_job_references: update_job_references).execute)
        end

        def response_for(result)
          return { run: result.payload[:run], errors: [] } if result.success?

          { run: nil, errors: [result.message], error_reason: start_error_reason(result.reason) }
        end

        def start_error_reason(reason)
          reason if Types::SecretsManagement::CiVariablesSecretsMigrationStartErrorReasonEnum::DESCRIPTIONS.key?(reason)
        end

        def find_object(project_path:)
          resolve_project(full_path: project_path)
        end
      end
    end
  end
end
