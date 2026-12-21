# frozen_string_literal: true

module Resolvers
  module Organizations
    class OrganizationUsersResolver < BaseResolver
      include Gitlab::Graphql::Authorize::AuthorizeResource
      include LooksAhead
      include ::Organizations::ChecksUserAutocompleteRateLimit

      type Types::Organizations::OrganizationUserType.connection_type, null: true

      authorize :read_organization_user

      argument :search, GraphQL::Types::String,
        required: false,
        description: 'Search query for the name, username, or public email of the user. ' \
          'Partial matches require at least 3 characters. ' \
          'When the search takes too long, the field returns an error with `extensions.code` `search_too_broad`.'

      alias_method :organization, :object

      def resolve_with_lookahead(search: nil)
        authorize!(object)
        check_search_rate_limit!(search)

        organization_users = apply_lookahead(organization_users(search))
        return organization_users if search.blank?

        ::Gitlab::Graphql::Pagination::Keyset::TimeLimitedConnection.new(
          organization_users,
          error_message: 'The user search took too long. Try a more specific search term.',
          error_code: 'search_too_broad',
          context: context
        )
      end

      private

      def organization_users(search)
        ::Organizations::OrganizationUsersFinder
          .new(organization: organization, current_user: context[:current_user], search: search)
          .execute
      end

      def preloads
        {
          user: [:user],
          badges: [{ user: [:identities] }]
        }
      end
    end
  end
end

Resolvers::Organizations::OrganizationUsersResolver.prepend_mod
