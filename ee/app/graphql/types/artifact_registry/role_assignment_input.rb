# frozen_string_literal: true

module Types
  module ArtifactRegistry
    class RoleAssignmentInput < BaseInputObject
      graphql_name 'ArtifactCentralRoleAssignmentInput'
      description 'Single Artifact Central role assignment.'

      argument :assignee_id, ::Types::GlobalIDType[::User],
        required: true,
        description: 'Global ID of the user to grant the role to.'

      argument :resource_id, GraphQL::Types::String,
        required: true,
        description: 'UUID of the Artifact Central resource (repository or namespace) the role applies to.'

      argument :role, ::Types::ArtifactRegistry::RoleEnum,
        required: true,
        description: 'Artifact Central role to grant.'
    end
  end
end
