# frozen_string_literal: true

module Types
  module SecretsManagement
    class CiVariablesSecretsMigrationRunStateEnum < BaseEnum
      graphql_name 'CiVariablesSecretsMigrationRunState'
      description 'State of a migration of CI/CD variables to secrets.'

      DESCRIPTIONS = {
        running: 'Secrets are being created.',
        finished: 'Every selected variable was processed.'
      }.freeze

      ::SecretsManagement::CiVariablesMigration::Run.states.each_key do |state|
        value state.upcase, value: state, description: DESCRIPTIONS.fetch(state.to_sym)
      end

      # Computed from a stale running run, not stored.
      value 'INTERRUPTED', value: 'interrupted',
        description: 'Background jobs of the migration made no progress for 15 minutes. A delayed job can still ' \
          'resume it, and starting a migration replaces it.'
    end
  end
end
