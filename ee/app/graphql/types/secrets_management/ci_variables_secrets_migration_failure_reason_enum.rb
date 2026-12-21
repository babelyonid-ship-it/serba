# frozen_string_literal: true

module Types
  module SecretsManagement
    class CiVariablesSecretsMigrationFailureReasonEnum < BaseEnum
      graphql_name 'CiVariablesSecretsMigrationFailureReason'
      description 'Reason a secret could not be created from a CI/CD variable.'

      DESCRIPTIONS = {
        secret_operation_in_progress: 'Another secret operation on the project was in progress.',
        openbao_unavailable: 'Secrets manager could not be reached or did not respond in time. ' \
          'A partly created secret may exist.',
        create_failed: 'Secrets manager rejected the secret. A partly created secret may exist.',
        secret_exists: 'Secret with the same name already exists.',
        variable_changed: 'Variable was deleted, or changed so that it can no longer be migrated as selected.',
        access_lost: 'User who runs the migration can no longer manage CI/CD variables or create secrets.',
        entitlement_blocked: 'GitLab Secrets Manager subscription no longer allows creating secrets.',
        project_inactive: 'Project was archived or marked for deletion.',
        secrets_manager_inactive: 'Secrets manager of the project was disabled.',
        interrupted: 'Migration stopped before the secret was created. If the secret was being created, ' \
          'a partly created secret may exist.'
      }.freeze

      ::SecretsManagement::CiVariablesMigration::Item.failure_reasons.each_key do |reason|
        value reason.upcase, value: reason, description: DESCRIPTIONS.fetch(reason.to_sym)
      end
    end
  end
end
