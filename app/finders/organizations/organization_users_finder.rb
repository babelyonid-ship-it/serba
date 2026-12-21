# frozen_string_literal: true

# Organizations::OrganizationUsersFinder
#
# Used to find Users of an Organization
module Organizations
  class OrganizationUsersFinder
    # Fewer matching members are sorted and paged directly; more means the users_pkey walk is cheap enough.
    SPARSE_SEARCH_LIMIT = 30_000

    # @param organization [Organizations::Organization]
    # @param current_user [User]
    # @param search [String, nil] filters by user name, username, or public email
    def initialize(organization:, current_user:, search: nil)
      @organization = organization
      @current_user = current_user
      @search = search
    end

    def execute
      return Organizations::OrganizationUser.none if organization.nil? || !authorized?

      by_search
    end

    private

    attr_reader :organization, :current_user, :search

    def all_organization_users
      return organization.organization_users if read_admin_users?

      organization.organization_users.without_forbidden_user_states
    end

    def by_search
      return all_organization_users if search.blank?

      users = User.search(search, use_minimum_char_limit: true).without_order
      users = users.without_forbidden_states unless read_admin_users?

      matches = organization.organization_users.with_matching_users(users, limit: SPARSE_SEARCH_LIMIT)
      return Organizations::OrganizationUser.newest_first_among(matches, organization) if sparse?(matches)

      organization.organization_users.with_matching_users_newest_first(users)
    end

    # @note The planner's estimate for ILIKE '%term%' is often wrong, so count real matches. Dense terms keep the
    #   users_pkey walk, which finds a page quickly. A probe timeout is ambiguous (dense or slow), so it takes the
    #   walk, which ends as search_too_broad within its own timeout if the term is not dense.
    def sparse?(matches)
      ApplicationRecord.with_fast_read_statement_timeout { matches.count } < SPARSE_SEARCH_LIMIT # rubocop:disable Performance/ActiveRecordSubtransactionMethods -- read-only, so a savepoint inside a caller's timeout block gets no subtransaction ID
    rescue ActiveRecord::QueryCanceled => e # rubocop:disable Database/RescueQueryCanceled -- a slow probe falls back to the dense plan, which has its own timeout
      Gitlab::ErrorTracking.log_exception(e)
      false
    end

    def read_admin_users?
      Ability.allowed?(current_user, :read_admin_users, organization)
    end

    def authorized?
      Ability.allowed?(current_user, :read_organization_user, organization)
    end
  end
end
