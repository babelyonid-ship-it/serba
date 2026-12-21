# frozen_string_literal: true

module Mutations
  module SecretsManagement
    module CiVariablesMigration
      class Start < BaseStart
        graphql_name 'CiVariablesSecretsMigrationStart'
        description 'Starts copying CI/CD variables of a project to secrets in its secrets manager, in the ' \
          'background. The variables are not changed. Replaces the previous migration of the project.'

        authorize_granular_token permissions: [:read_variable, :create_secret],
          boundary_argument: :project_path, boundary_type: :project

        def resolve(**args)
          start(**args, update_job_references: false)
        end
      end
    end
  end
end
