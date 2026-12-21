# frozen_string_literal: true

module Types
  module PermissionTypes
    module Members
      class GroupMember < BasePermissionType
        graphql_name 'GroupMemberPermissions'

        authorize_granular_token parent_authorizes: :read_member

        abilities :read_group, :create_projects, :create_custom_emoji, :remove_group

        permission_field :view_edit_page

        def view_edit_page
          Ability.any_allowed?(context[:current_user], ::GroupPolicy::EDIT_PAGE_PERMISSIONS, object)
        end
      end
    end
  end
end
