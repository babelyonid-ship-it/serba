# frozen_string_literal: true

module Types
  module Security
    class DependencyFirewallType < BaseObject
      graphql_name 'DependencyFirewall'
      description 'Dependency firewall of a top-level group.'
      feature_category :dependency_firewall

      authorize :read_dependency_firewall
      authorize_granular_token permissions: :read_dependency_firewall,
        boundary: :itself, boundary_type: :group, assignable_when: [:saas]

      field :status, ::Types::Security::DependencyFirewallStatusEnum, null: false,
        experiment: { milestone: '19.8' },
        description: 'Status of the dependency firewall.'

      def status
        object.dependency_firewall_enabled ? :on : :off
      end
    end
  end
end
