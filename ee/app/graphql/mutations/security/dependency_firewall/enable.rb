# frozen_string_literal: true

module Mutations
  module Security
    module DependencyFirewall
      class Enable < BaseMutation
        graphql_name 'DependencyFirewallEnable'
        description 'Turns on the dependency firewall for a top-level group. Premium and Ultimate only. ' \
          'Does not turn it on outside GitLab.com, or if the `dependency_firewall_access` or ' \
          '`dependency_firewall_plg_entry` feature flag is disabled.'

        include Mutations::ResolvesGroup

        feature_category :dependency_firewall

        ENABLE_FAILED_ERROR = 'Dependency firewall could not be turned on.'

        # The payload's DependencyFirewall type requires read_dependency_firewall,
        # so users and tokens are checked for both permissions.
        authorize :enable_dependency_firewall, :read_dependency_firewall

        authorize_granular_token permissions: [:enable_dependency_firewall, :read_dependency_firewall],
          boundary_argument: :group_path,
          boundary_type: :group,
          assignable_when: [:saas]

        argument :group_path,
          GraphQL::Types::ID,
          required: true,
          description: 'Full path of the top-level group to turn on the dependency firewall for.'

        field :dependency_firewall,
          ::Types::Security::DependencyFirewallType,
          null: true,
          description: 'Dependency firewall of the group, also returned on error with its current status.'

        def resolve(group_path:)
          group = authorized_find!(group_path: group_path)
          return { dependency_firewall: group, errors: [] } if group.dependency_firewall_enabled

          updated = ::Groups::UpdateService.new(group, current_user, dependency_firewall_enabled: true).execute

          # The service can return true after dropping the setting from its params.
          return { dependency_firewall: group, errors: [] } if updated && group.dependency_firewall_enabled

          errors = errors_on_object(group).presence || [ENABLE_FAILED_ERROR]

          { dependency_firewall: group.reset, errors: errors }
        end

        private

        def find_object(group_path:)
          resolve_group(full_path: group_path)
        end
      end
    end
  end
end
