# frozen_string_literal: true

FactoryBot.define do
  factory :merge_requests_risk_assessment, class: 'MergeRequests::RiskAssessment' do
    merge_request
    project_id { merge_request.target_project_id }
    head_sha { Digest::SHA256.hexdigest('head') }
    sequence(:patch_id_sha) { |n| Digest::SHA256.hexdigest("patch-#{n}") }
    criteria_digest { Digest::SHA256.hexdigest('criteria') }
    schema_version { 1 }
    criteria_data do
      [[[2, merge_request.target_project_id, Digest::SHA256.hexdigest('criteria-file')]], [['db', 2, 3, [], 1]]]
    end

    trait :completed do
      status { 1 }
      completed_at { Time.current }
      risk_level { :high }
      changed_files_count { 2 }
      assessed_files_count { 1 }
      results_data { [[0, 2, 3, 'Adds a NOT NULL column without a default.']] }
    end

    trait :failed do
      status { 2 }
      failure_reason { :session_failed }
    end
  end
end
