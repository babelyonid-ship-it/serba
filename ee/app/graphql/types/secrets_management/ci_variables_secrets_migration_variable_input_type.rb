# frozen_string_literal: true

module Types
  module SecretsManagement
    class CiVariablesSecretsMigrationVariableInputType < BaseInputObject
      graphql_name 'CiVariablesSecretsMigrationVariableInput'
      description 'CI/CD variable to migrate to a secret.'

      argument :variable_id, ::Types::GlobalIDType[::Ci::Variable],
        required: true,
        description: 'Global ID of the project CI/CD variable.'

      argument :secret_name, GraphQL::Types::String,
        required: true,
        description: 'Name of the secret. Can contain only letters, digits, and underscores, up to 255 ' \
          'characters. Must differ from the other secret names in the migration and from the names of ' \
          'existing secrets.'

      argument :branch, GraphQL::Types::String,
        required: false,
        description: 'Branch the secret is limited to: `*` for all branches, or one of `branchOptions`. ' \
          'Defaults to the `defaultBranch` of the variable.'
    end
  end
end
