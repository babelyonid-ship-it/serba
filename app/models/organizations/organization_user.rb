# frozen_string_literal: true

module Organizations
  class OrganizationUser < ApplicationRecord
    include ActiveModel::Dirty

    OWNER_USER_IDS_CACHE = :organization_owner_user_ids
    DELETE_BATCH_SIZE = 1000
    SKIP_HOME_ORGANIZATION_USER_CHECK = 'organizations.skip_home_organization_user_check'

    belongs_to :organization, inverse_of: :organization_users, optional: false
    belongs_to :user, inverse_of: :organization_users, optional: false

    validates :user, uniqueness: { scope: :organization_id }
    validates :access_level, presence: true

    validate :last_owner_access_level_change, if: :access_level_changed?

    before_destroy :ensure_user_keeps_home_organization
    before_destroy :ensure_user_has_an_organization

    after_commit { self.class.forget_owner_user_ids(organization_id) }

    enum :access_level, {
      # Until we develop more access_levels, we really don't know if the default access_level will be what we think of
      # as a guest. For now, we'll set to same value as guest, but call it default to denote the current ambivalence.
      default: Gitlab::Access::GUEST,
      owner: Gitlab::Access::OWNER
    }

    def self.supported_keyset_orderings
      { user_id: [:asc, :desc] }
    end

    scope :owners, -> { where(access_level: Gitlab::Access::OWNER) }
    scope :in_organization, ->(organization) { where(organization: organization) }
    scope :with_active_users, -> { joins(:user).merge(User.active) }
    # A correlated subquery, not a join: a join lets the planner walk users_pkey from the start on every keyset page.
    scope :without_forbidden_user_states, -> do
      user_state = User.select(:state).where(User.arel_table[:id].eq(arel_table[:user_id]))
      where(Arel::Nodes::Grouping.new(user_state.arel).not_in(User::FORBIDDEN_SEARCH_STATES))
    end
    scope :by_user, ->(user) { where(user: user) }
    scope :preload_users, -> { preload(:user) }

    # @param users [ActiveRecord::Relation] the users to match
    # @return [ActiveRecord::Relation]
    # @note The keyset is on users.id, not user_id, so the page cursor is an index condition on users_pkey.
    def self.with_matching_users_newest_first(users)
      joins(:user).merge(users).reorder(Gitlab::Pagination::Keyset::Order.build([
        Gitlab::Pagination::Keyset::ColumnOrderDefinition.new(
          attribute_name: 'user_id',
          order_expression: User.arel_table[:id].desc,
          nullable: :not_nullable
        )
      ]))
    end

    # @note No ORDER BY, so a large organization can start from the users' trigram indexes.
    def self.with_matching_users(users, limit:)
      joins(:user).merge(users).limit(limit)
    end

    # @note The LIMIT on matches keeps the planner from pushing the page cursor into them and walking users_pkey.
    def self.newest_first_among(matches, organization)
      raise ArgumentError, 'matches must have a LIMIT' unless matches.limit_value

      from(matches, table_name).keyset_order_by_user_id(organization, :desc).extending(MatchesSubqueryPaging)
    end

    # @note Pages on organization_users.user_id: joining users again lets the planner merge-join on users_pkey.
    module MatchesSubqueryPaging
      def matched_users_after(user_id)
        where(arel_table[:user_id].gt(user_id)).reorder(arel_table[:user_id].asc)
      end
    end

    # @param user_id [Integer] the user id to resume after
    # @return [ActiveRecord::Relation]
    # @note The cursor is on users.id, not user_id, so it is an index condition on users_pkey.
    def self.matched_users_after(user_id)
      users = User.arel_table

      joins(:user).where(users[:id].gt(user_id)).reorder(users[:id].asc)
    end

    def self.keyset_order_by_user_id(organization, direction)
      column = arel_table[:user_id]

      in_organization(organization).reorder(Gitlab::Pagination::Keyset::Order.build([
        Gitlab::Pagination::Keyset::ColumnOrderDefinition.new(
          attribute_name: 'user_id',
          order_expression: direction.to_s == 'desc' ? column.desc : column.asc,
          nullable: :not_nullable
        )
      ]))
    end

    # The subset of user_ids that are members of organization. One query for a
    # whole batch, so a caller checking many users does not issue a lookup per
    # user. The unique index on (organization_id, user_id) caps the result at
    # user_ids.size, which is what the limit states.
    def self.member_ids_among(organization, user_ids)
      return [] if user_ids.empty?

      in_organization(organization)
        .where(user_id: user_ids)
        .limit(user_ids.size)
        .pluck(:user_id)
    end

    # @note Skips callbacks and Organizations::OrganizationUsers::DestroyService, so it is only for
    #   removing an organization. Run it in the transaction that destroys the organization.
    def self.delete_for_organization(organization)
      in_organization(organization).each_batch(of: DELETE_BATCH_SIZE) do |batch|
        batch.delete_all
      end

      forget_owner_user_ids(organization.id)
    end

    # @note Skips the home-membership trigger's FOR SHARE lookup of each member's users row, so it is only
    #   for removing an organization. Transaction-local, and users.fk_d7b9ff90af still guards destroy!.
    def self.without_home_organization_check
      raise ArgumentError, 'Run inside the organization destroy transaction' unless connection.transaction_open?

      connection.select_value("SELECT set_config('#{SKIP_HOME_ORGANIZATION_USER_CHECK}', 'true', true)")
      yield.tap do
        connection.select_value("SELECT set_config('#{SKIP_HOME_ORGANIZATION_USER_CHECK}', '', true)")
      end
    end

    def self.member?(organization, user)
      organization.organization_users.exists?(user: user)
    end

    def self.owner?(organization, user)
      organization.organization_users.owners.exists?(user: user)
    end

    # @note Cached for the request or Sidekiq job. Writes that skip callbacks and change owners must call
    #   .forget_owner_user_ids.
    def self.owner_user_ids(organization)
      Gitlab::SafeRequestStore.fetch([OWNER_USER_IDS_CACHE, organization.id]) do
        # rubocop:disable Database/AvoidUsingPluckWithoutLimit -- few owners, and not used with IN clause
        organization.organization_users.owners.pluck(:user_id)
        # rubocop:enable Database/AvoidUsingPluckWithoutLimit
      end
    end

    def self.forget_owner_user_ids(organization_id)
      Gitlab::SafeRequestStore.delete([OWNER_USER_IDS_CACHE, organization_id])

      nil
    end

    def self.membership_for(organization, user)
      organization.organization_users.by_user(user).first
    end

    def self.create_owner(organization, user)
      organization.organization_users.owners.create(user: user)
    end

    def self.update_home_organization_record_for(user, user_is_admin:)
      find_or_initialize_by(
        user_id: user.id, organization_id: user.organization_id
      ).tap do |record|
        record.access_level = home_organization_access_level(user_is_admin: user_is_admin)
        record.save!
        record.revoke_owner_role if record.saved_change_to_access_level?(from: 'owner', to: 'default')
      end
    end

    def self.home_organization_access_level(user_is_admin: false)
      if user_is_admin
        :owner
      else
        :default
      end
    end

    def self.create_organization_record_for(user_id, organization_id)
      # Use upsert directly rather than find_by + upsert to avoid an extra SELECT per member.
      # The ON CONFLICT DO NOTHING clause (via on_duplicate: :skip) handles the case where the
      # record already exists, so the preceding find_by is redundant.
      #
      # We use upsert for these reasons:
      #    - No subtransactions
      #    - Due to the use of `on_duplicate: :skip`, we are essentially issuing a `ON CONFLICT DO NOTHING`.
      #       - Postgres will take care of skipping the record without errors if a similar record was created
      #         by then in another thread.
      #       - There is no explicit error being thrown because we said "ON CONFLICT DO NOTHING".
      #         With this we avoid both the problems with subtransactions that could arise when we upgrade Rails,
      #         see https://gitlab.com/gitlab-org/gitlab/-/issues/439567, and also with race conditions.
      upsert(
        { organization_id: organization_id, user_id: user_id, access_level: :default },
        unique_by: [:organization_id, :user_id],
        on_duplicate: :skip # Do not change access_level, could make :owner :default
      )
    end

    # The admin flag is written by sign-in flows and setters with no acting
    # user, so the demoted user revokes their own tuple (IAM's self-delete rule).
    def revoke_owner_role
      return unless ::Authz::Organizations::OwnerRoleSync.enabled?

      ::Authz::Organizations::RevokeOwnerRoleWorker.perform_async(organization_id, user_id, user_id)
    end

    def last_owner?
      return false unless owner?

      other_eligible_owners.empty?
    end

    private

    def other_owners
      @other_owners ||= organization.organization_users.owners.id_not_in(id)
    end

    # The owners that could hold the organization on their own if this row gave
    # up ownership. An inactive user cannot, so an active user is only replaceable
    # by another active one. Both the policy and the validation read this, so the
    # two cannot drift apart.
    def other_eligible_owners
      return other_owners.with_active_users if user.active?

      other_owners
    end

    # users.organization_id must always point at an organization the user is a member of.
    def ensure_user_keeps_home_organization
      return unless user
      return unless organization_id == user.organization_id

      errors.add(:base, _('You cannot delete a user from their home organization'))

      throw :abort # rubocop:disable Cop/BanCatchThrow -- Halt the destroy callback to keep the home organization membership
    end

    def ensure_user_has_an_organization
      return unless user

      return unless user.organization_users.id_not_in(id).empty?

      errors.add(:base, _('A user must associate with at least one organization'))

      throw :abort # rubocop:disable Cop/BanCatchThrow -- Halt the destroy callback to keep the user in an organization
    end

    # Cannot call last_owner?, because access_level already holds the new value
    # here, so its owner? guard would be false during the very demotion this
    # validation exists to stop.
    def last_owner_access_level_change
      return unless access_level_was == 'owner' && other_eligible_owners.empty?

      errors.add(:base, _('You cannot change the access of the last owner from the organization'))
    end
  end
end
