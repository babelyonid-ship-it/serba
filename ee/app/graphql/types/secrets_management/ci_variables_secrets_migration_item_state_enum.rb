# frozen_string_literal: true

module Types
  module SecretsManagement
    class CiVariablesSecretsMigrationItemStateEnum < BaseEnum
      graphql_name 'CiVariablesSecretsMigrationItemState'
      description 'State of one CI/CD variable in a migration to secrets.'

      DESCRIPTIONS = {
        waiting: 'Secret is not created yet.',
        creating: 'Secret is being created.',
        created: 'Secret was created.',
        failed: 'Secret could not be created.'
      }.freeze

      ::SecretsManagement::CiVariablesMigration::Item.states.each_key do |state|
        value state.upcase, value: state, description: DESCRIPTIONS.fetch(state.to_sym)
      end
    end
  end
end
