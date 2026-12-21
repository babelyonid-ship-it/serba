# frozen_string_literal: true

module Mutations
  module ArtifactRegistry
    module Role
      class Grant < BaseMutation
        graphql_name 'ArtifactCentralRoleGrant'
        description 'Grants an Artifact Central role to a user on a resource. ' \
          'Replaces any role the user already holds on that resource.'

        argument :assignee_id, ::Types::GlobalIDType[::User],
          required: true,
          description: 'Global ID of the user to grant the role to.'

        argument :resource_id, GraphQL::Types::String,
          required: true,
          description: 'UUID of the Artifact Central resource (repository or namespace) the role applies to.'

        argument :role, ::Types::ArtifactRegistry::RoleEnum,
          required: true,
          description: 'Artifact Central role to grant.'

        def resolve(assignee_id:, resource_id:, role:)
          assignee = GitlabSchema.object_from_id(assignee_id, expected_type: ::User).sync

          result = ::ArtifactRegistry::GrantRoleAssignmentsService.new(
            current_user: current_user,
            organization: context[:current_organization],
            assignments: [{ assignee: assignee, resource_id: resource_id, role: role }]
          ).execute

          { errors: result.errors }
        end
      end
    end
  end
end
