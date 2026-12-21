# frozen_string_literal: true

FactoryBot.define do
  factory :dependency_firewall_monitored_package, class: 'Security::DependencyFirewallMonitoredPackage' do
    transient do
      project { association(:project, :in_group) }
    end

    project_id { project.id }
    namespace_id { project.root_ancestor.id }
    category { :malicious }
    sequence(:identifier) { |n| "pkg:npm/package-#{n}@1.0.0" }
    first_seen_at { Time.current }
    last_seen_at { Time.current }
    events_count { 1 }

    trait :vulnerability do
      category { :vulnerability }
      severity { :high }
    end
  end
end
