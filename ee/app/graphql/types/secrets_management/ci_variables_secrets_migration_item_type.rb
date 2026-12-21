# frozen_string_literal: true

module Types
  module SecretsManagement
    # rubocop:disable Graphql/AuthorizeTypes -- CiVariablesSecretsMigrationRunResolver returns the run only to users who can manage CI/CD variables and create secrets
    class CiVariablesSecretsMigrationItemType < BaseObject
      graphql_name 'CiVariablesSecretsMigrationItem'
      description 'CI/CD variable selected in a migration to secrets.'

      authorize_granular_token parent_authorizes: :read_variable

      field :id, ::Types::GlobalIDType[::SecretsManagement::CiVariablesMigration::Item],
        null: false,
        description: 'Global ID of the item.'

      field :state, Types::SecretsManagement::CiVariablesSecretsMigrationItemStateEnum,
        null: false,
        description: 'State of the item. Open items of an interrupted migration keep their state until ' \
          'a delayed job resumes the migration or a new migration starts.'

      field :variable_key, GraphQL::Types::String,
        null: false,
        description: 'Key of the variable when it was selected.'

      # rubocop:disable GraphQL/ExtractType -- a snapshot stored on the item, not the live variable
      field :variable_type, ::Types::Ci::VariableTypeEnum,
        null: false,
        description: 'Type of the variable when it was selected. A job reads the secret of an `ENV_VAR` ' \
          'variable as a value only when its `secrets` entry sets `file: false`.'
      # rubocop:enable GraphQL/ExtractType

      field :environment, GraphQL::Types::String,
        null: false,
        method: :variable_environment_scope,
        description: 'Environment of the secret, from the environment scope of the variable.'

      field :secret_name, GraphQL::Types::String, null: false, description: 'Name of the secret.'

      field :branch, GraphQL::Types::String,
        null: true,
        method: :secret_branch,
        description: 'Branches that can access the secret.'

      field :failure_reason, Types::SecretsManagement::CiVariablesSecretsMigrationFailureReasonEnum,
        null: true,
        description: 'Reason the secret was not created. Null unless the state is `FAILED`.'

      field :updated_at, Types::TimeType,
        null: false,
        description: 'Timestamp of the last change of the item. For a created secret, when it was created.'
    end
    # rubocop:enable Graphql/AuthorizeTypes
  end
end
