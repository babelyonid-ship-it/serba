# frozen_string_literal: true

module Types
  module PermissionTypes
    class OrganizationUser < BasePermissionType
      graphql_name 'OrganizationUserPermissions'

      authorize_granular_token parent_authorizes: :read_organization_user

      abilities :delete_organization_user

      # Keeps the public adminOrganization field; the permission behind it is update_organization.
      permission_field :admin_organization,
        resolver_method: :can_update_organization?,
        description: 'If `true`, the user can perform `update_organization` on this resource'

      def can_update_organization?
        Ability.allowed?(context[:current_user], :update_organization, object)
      end
    end
  end
end
