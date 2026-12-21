# frozen_string_literal: true

FactoryBot.define do
  factory :finding_token_status, class: 'Vulnerabilities::FindingTokenStatus' do
    finding { association(:vulnerabilities_finding, **@overrides.slice(:project).compact, strategy: :create) }

    vulnerability_occurrence_id { finding.id }
    last_verified_at { Time.current }

    status { :active }

    trait :with_secret_detection_finding do
      finding do
        association(
          :vulnerabilities_finding, :with_secret_detection, **@overrides.slice(:project).compact, strategy: :create
        )
      end
    end

    trait :inactive do
      status { :inactive }
    end

    trait :unknown do
      status { :unknown }
    end
  end
end
