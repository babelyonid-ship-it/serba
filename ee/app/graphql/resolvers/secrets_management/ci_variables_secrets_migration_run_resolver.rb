# frozen_string_literal: true

module Resolvers
  module SecretsManagement
    class CiVariablesSecretsMigrationRunResolver < BaseResolver
      include ::SecretsManagement::ResolverErrorHandling

      type ::Types::SecretsManagement::CiVariablesSecretsMigrationRunType, null: true

      authorize_granular_token permissions: :read_variable, boundary: :project, boundary_type: :project

      alias_method :secrets_manager, :object

      def resolve
        project = secrets_manager.project
        return unless Feature.enabled?(:secrets_manager_ci_variables_migration_phase1, project)
        return unless can_migrate?(project)

        ::SecretsManagement::CiVariablesMigration::Run.for_namespace(project.project_namespace)
      end

      private

      def can_migrate?(project)
        Ability.allowed?(current_user, :read_variable, project) &&
          Ability.allowed?(current_user, :create_project_secrets, project)
      end
    end
  end
end
