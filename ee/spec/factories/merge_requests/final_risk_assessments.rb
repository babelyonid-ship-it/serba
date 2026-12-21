# frozen_string_literal: true

FactoryBot.define do
  factory :merge_requests_final_risk_assessment, class: 'MergeRequests::FinalRiskAssessment' do
    merge_request
    project_id { merge_request.target_project_id }
    merged_at { Time.current }
    assessed_at { Time.current }
    risk_level { :high }
    changed_files_count { 2 }
    assessed_files_count { 1 }
    head_sha { Digest::SHA256.hexdigest('head') }
    patch_id_sha { Digest::SHA256.hexdigest('patch') }
    criteria_digest { Digest::SHA256.hexdigest('criteria') }
    schema_version { 1 }
    criteria_data do
      [[[2, merge_request.target_project_id, Digest::SHA256.hexdigest('criteria-file')]], [['db', 2, 3, [], 1]]]
    end
    results_data { [[0, 2, 3, 'Adds a NOT NULL column without a default.']] }
  end
end
