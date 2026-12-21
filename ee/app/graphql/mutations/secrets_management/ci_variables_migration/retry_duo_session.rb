# frozen_string_literal: true

module Mutations
  module SecretsManagement
    module CiVariablesMigration
      class RetryDuoSession < BaseMutation
        graphql_name 'CiVariablesSecretsMigrationRetryDuoSession'
        description 'Starts a GitLab Duo session of the current CI/CD variable migration again, for the same ' \
          'secrets. Use it when the session did not start or failed.'

        include ResolvesProject
        include ::SecretsManagement::MutationErrorHandling
        include ::SecretsManagement::RequiresActiveNamespace
        include ::SecretsManagement::EnforcesWriteEntitlement

        enforces_write_entitlement_for :duo_session, find_by: :project_path

        authorize :read_variable, :create_secret, :create_duo_workflow
        authorize_granular_token permissions: [:read_variable, :create_secret, :create_duo_workflow],
          boundary_argument: :project_path, boundary_type: :project

        argument :project_path, GraphQL::Types::ID,
          required: true,
          description: 'Project of the migration.'

        argument :session_id, GraphQL::Types::String,
          required: true,
          description: 'ID of the session to start again.'

        field :duo_session, Types::SecretsManagement::CiVariablesSecretsMigrationDuoSessionType,
          null: true,
          description: 'Session that started again.'

        def resolve(project_path:, session_id:)
          project = authorized_find!(project_path: project_path)
          raise_if_namespace_inactive!(project)
          flag_enabled = Feature.enabled?(:secrets_manager_ci_variables_migration_phase1, project)
          raise_resource_not_available_error! unless flag_enabled

          response = ::SecretsManagement::CiVariablesMigration::RetryDuoSessionService
            .new(project, current_user, session_id: session_id).execute

          { duo_session: response.payload[:duo_session], errors: response.errors }
        end

        private

        def find_object(project_path:)
          resolve_project(full_path: project_path)
        end
      end
    end
  end
end
