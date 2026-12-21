# frozen_string_literal: true

module Mutations
  module SecretsManagement
    module CiVariablesMigration
      class StartWithDuo < BaseStart
        graphql_name 'CiVariablesSecretsMigrationStartWithDuo'
        description 'Starts a migration like `ciVariablesSecretsMigrationStart`. Once it finishes, GitLab Duo opens ' \
          'a draft merge request that updates the jobs to use the secrets.'

        # The run's job starts the GitLab Duo session as the user, so a token also needs the permission that
        # `Mutations::Ai::DuoWorkflows::Create` checks.
        authorize_granular_token permissions: [:read_variable, :create_secret, :create_duo_workflow],
          boundary_argument: :project_path, boundary_type: :project

        def resolve(**args)
          start(**args, update_job_references: true)
        end
      end
    end
  end
end
