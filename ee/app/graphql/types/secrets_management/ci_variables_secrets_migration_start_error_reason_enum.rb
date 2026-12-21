# frozen_string_literal: true

module Types
  module SecretsManagement
    class CiVariablesSecretsMigrationStartErrorReasonEnum < BaseEnum
      graphql_name 'CiVariablesSecretsMigrationStartErrorReason'
      description 'Reason a migration of CI/CD variables to secrets did not start.'

      DESCRIPTIONS = {
        run_in_progress: 'Another migration of the project is running.',
        invalid_variables: 'Selected variable is gone, changed, selected twice, or can no longer be migrated ' \
          'with the chosen branch.',
        invalid_items: 'Item to retry is gone, or its secret did not fail.',
        invalid_secret_names: 'Secret name is not valid, is given twice, or is already the name of a secret.',
        secrets_limit_exceeded: 'Selection does not fit in the number of secrets the project can still add.',
        access_lost: 'User cannot manage CI/CD variables or create secrets.',
        project_inactive: 'Project is archived or pending deletion.',
        secrets_manager_inactive: 'Secrets manager of the project is not active.',
        entitlement_blocked: 'GitLab Secrets Manager subscription does not allow creating secrets.'
      }.freeze

      DESCRIPTIONS.each do |reason, description|
        value reason.to_s.upcase, value: reason, description: description
      end
    end
  end
end
