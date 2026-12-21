# frozen_string_literal: true

FactoryBot.define do
  factory :dependency_management_remediation_dismissal, class: 'DependencyManagement::RemediationDismissal' do
    remediation factory: [:dependency_management_remediation, :dismissed]
    project { remediation.project }
    version { remediation.target_version }
    dismissed_at { Time.current }
  end
end
