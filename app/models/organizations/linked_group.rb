# frozen_string_literal: true

module Organizations
  # An Organization can link one top-level group from the default organization, ahead of transferring that
  # group in. Members of the linked group, its subgroups and its projects become users of the Organization (see
  # Organizations::LinkedGroupMember).
  class LinkedGroup < ApplicationRecord
    self.table_name = 'organization_linked_groups'

    belongs_to :organization, class_name: 'Organizations::Organization', optional: false,
      inverse_of: :organization_linked_group
    belongs_to :group, class_name: '::Group', optional: false

    validates :organization, uniqueness: true
    validates :group, uniqueness: { message: ->(*) { _('is already linked to another organization') } }
    validate :organization_is_not_default, if: :organization
    validate :group_is_linkable, if: :group
    validate :organization_has_no_groups, on: :create, if: :organization
    validate :link_is_unchanged, on: :update

    after_commit :backfill_users, on: :create

    def self.enabled_for?(organization)
      ::Organizations::Release.enabled?(:org_linked_group, organization)
    end

    # @return [Integer, nil] the id of the Organization that links the group
    # @note The unique index on group_id bounds this to one row.
    def self.organization_id_linked_to(group_id)
      where(group_id: group_id).pick(:organization_id)
    end

    # @note Returns nil for a stale link (see {.linked?}) and never falls back to the default organization.
    def self.organization_uuid_linked_to(root_namespace_id)
      link = eager_load(:group, :organization).find_by(group_id: root_namespace_id)
      return unless link

      organization = link.organization
      return unless linked?(organization)
      return unless enabled_for?(organization)

      organization.uuid
    end

    # @return [Integer, nil] the id of the group the Organization links, when linking is enabled for it
    def self.group_id_linked_to(organization)
      return if organization.default? || !enabled_for?(organization)

      organization.organization_linked_group&.group_id
    end

    # @note Counts the tree with `within`, an index-only scan, because it can hold tens of thousands of groups.
    # @return [Integer] groups in the linked tree that the Organization does not already own, 0 when none apply
    def self.group_tree_count_for(organization)
      group_id = group_id_linked_to(organization)
      return 0 if group_id.nil? || ::Group.in_organization(organization).exists?(group_id)

      ::Group.within([group_id]).count
    end

    # @note The single predicate for behaviour that exists only while an Organization is linked. A link outlives a
    #   transfer of its group, so it counts only while the group is a top-level group in the default organization.
    # @todo Remove with linked organizations: https://gitlab.com/gitlab-org/gitlab/-/work_items/645290
    def self.linked?(organization)
      group = organization.organization_linked_group&.group

      group.present? && group.root? && ::Organizations::Organization.default?(group.organization_id)
    end

    def self.delete_for_root_group(group)
      where(group_id: group.id).delete_all
    end

    def self.delete_for_organization(organization)
      where(organization_id: organization.id).delete_all
    end

    private

    # @note Members who joined before the link become users of the Organization too.
    def backfill_users
      return unless self.class.enabled_for?(organization)

      ::Organizations::LinkedGroups::BackfillUsersWorker.perform_async(organization_id)
    end

    def organization_is_not_default
      return unless organization.default?

      errors.add(:organization, _("can't be the default organization"))
    end

    # @note A link is the first stage of moving a group into an empty Organization.
    def organization_has_no_groups
      return unless organization.groups.top_level.exists?

      errors.add(:organization, _('already has top-level groups'))
    end

    # @note A link is set once. It ends by deletion, when its group transfers into the Organization or either side
    #   is deleted.
    def link_is_unchanged
      errors.add(:organization, _('cannot be changed')) if organization_id_changed?
      errors.add(:group, _('cannot be changed')) if group_id_changed?
    end

    def group_is_linkable
      if !group.root?
        errors.add(:group, _('must be a top-level group'))
      elsif !::Organizations::Organization.default?(group.organization_id)
        errors.add(:group, _('must be in the default organization'))
      end
    end
  end
end
