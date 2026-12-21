# frozen_string_literal: true

FactoryBot.define do
  factory :vulnerabilities_partial_scan, class: 'Vulnerabilities::PartialScan' do
    scan { association(:security_scan, **@overrides.slice(:project).compact) }
    mode { :differential }
  end
end
