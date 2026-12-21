# frozen_string_literal: true

FactoryBot.define do
  factory :dependency_firewall_namespace_monitor_stat, class: 'Security::DependencyFirewallNamespaceMonitorStat' do
    namespace_id { association(:group).id }
  end
end
