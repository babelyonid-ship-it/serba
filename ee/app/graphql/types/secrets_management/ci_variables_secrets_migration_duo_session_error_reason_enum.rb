# frozen_string_literal: true

module Types
  module SecretsManagement
    class CiVariablesSecretsMigrationDuoSessionErrorReasonEnum < BaseEnum
      graphql_name 'CiVariablesSecretsMigrationDuoSessionErrorReason'
      description 'Reason a GitLab Duo session of a migration of CI/CD variables to secrets did not start.'

      # A reason without a value of its own, such as an error of the flow.
      FALLBACK = 'start_failed'

      DESCRIPTIONS = {
        no_secrets_created: 'Migration created no secrets.',
        flow_not_enabled: 'GitLab Duo Developer flow is not enabled for the project, or the user cannot run it.',
        config_timeout: 'CI/CD configuration took too long to load.',
        no_job_references: 'No jobs use the migrated variables.',
        multiple_environment_scopes: 'Jobs that use the migrated variables need a secret for each environment scope.',
        unsupported_job_names: 'Jobs that use the migrated variables have names that GitLab Duo cannot use.',
        too_many_jobs: 'Too many jobs use the migrated variables for one session.',
        access_lost: 'User cannot manage CI/CD variables or create secrets.',
        project_inactive: 'Project is archived or pending deletion.',
        secrets_manager_inactive: 'Secrets manager of the project is not active.',
        entitlement_blocked: 'GitLab Secrets Manager subscription does not allow creating secrets.',
        start_failed: 'Session did not start for another reason.'
      }.freeze

      DESCRIPTIONS.each do |reason, description|
        value reason.to_s.upcase, value: reason.to_s, description: description
      end
    end
  end
end
