# frozen_string_literal: true

module Types
  module Security
    class DependencyFirewallStatusEnum < BaseEnum
      graphql_name 'DependencyFirewallStatus'
      description 'Whether the dependency firewall is turned on for a top-level group.'

      value 'OFF', value: :off, description: 'Dependency firewall is turned off.'
      value 'ON', value: :on, description: 'Dependency firewall is turned on.'
    end
  end
end
