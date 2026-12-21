# frozen_string_literal: true

module Organizations
  # Adds each new member of a linked top-level group, its subgroups or its projects to the Organization that
  # links the group, alongside the member's own Organization, always with default access. Organization owners are
  # only granted when the link is created. See Organizations::LinkedGroup.
  module LinkedGroupMember
    extend ActiveSupport::Concern

    private

    # @note Called from Member#create_organization_user_record, after the member joins their own Organization.
    def create_linked_organization_user_record
      organization_id = linked_organization_id
      return if organization_id.nil? || organization_id == source.organization_id

      organization = ::Organizations::Organization.find_by_id(organization_id)
      return unless organization && ::Organizations::LinkedGroup.enabled_for?(organization)

      ::Organizations::OrganizationUser.create_organization_record_for(user_id, organization_id)
    end

    def linked_organization_id
      root_id = source.root_ancestor.id

      # Bulk adds create many members of one group in a request, so look the link up once.
      ::Gitlab::SafeRequestStore.fetch("organizations:linked_group:#{root_id}") do
        ::Organizations::LinkedGroup.organization_id_linked_to(root_id)
      end
    end
  end
end
