# frozen_string_literal: true

module SecretsManagement
  module CiVariablesMigration
    # Checks that the user, project, secrets manager, and entitlement still allow a migration run.
    # Each `*_failure_reason` method returns a symbol naming why the run must stop, or nil when it can continue.
    module RunChecks
      private

      def access_failure_reason
        return :project_inactive unless project.self_and_ancestors_active?
        return :access_lost unless current_user&.active? && Ability.allowed?(current_user, :read_variable, project)

        :secrets_manager_inactive unless project.reload_secrets_manager&.usable?
      end

      def write_failure_reason(entitlement_cache_ttl: nil)
        return :entitlement_blocked if validate_entitlement(action: 'written', cache_ttl: entitlement_cache_ttl)

        :access_lost unless Ability.allowed?(current_user, :create_project_secrets, project)
      end
    end
  end
end
