# frozen_string_literal: true

module EE
  module Resolvers
    module Organizations
      module GroupsResolver
        extend ActiveSupport::Concern
        extend ::Gitlab::Utils::Override

        prepended do
          before_connection_authorization do |groups, current_user, context|
            next unless context[:preload_group_access_levels]

            ::Preloaders::UserMaxAccessLevelInGroupsPreloader.new(groups, current_user).execute
          end
        end

        override :resolve_with_lookahead
        def resolve_with_lookahead(**args)
          context.scoped_set!(:preload_group_access_levels, true) if preload_access_levels?

          super
        end

        private

        override :finder_params
        def finder_params(args)
          super.merge(filter_expired_saml_session_groups: true)
        end

        # @note `plan` checks each group's member access, which Organization owners and admins skip.
        #   With the flag off, the preloader reads all of the user's memberships, so keep the per-group lookups.
        def preload_access_levels?
          return false unless current_user

          node_selection.selects?(:plan) &&
            ::Feature.enabled?(:preload_group_access_levels_by_hierarchy, current_user, type: :gitlab_com_derisk) &&
            !current_user.can_update_organization?(organization)
        end
      end
    end
  end
end
