# frozen_string_literal: true

# Seeds a running, a failed and a completed risk assessment for the earliest merge request, and the final
# risk assessment of the earliest merged merge request.
Gitlab::Seeder.quiet do
  sha = ->(label) { Digest::SHA256.hexdigest("merge_requests_risk_assessments:#{label}") }
  attributes = ->(merge_request) do
    project_id = merge_request.target_project_id

    {
      merge_request: merge_request,
      head_sha: sha.call('head'),
      criteria_digest: Digest::SHA256.hexdigest('merge_requests_risk_assessments:criteria'),
      schema_version: MergeRequests::RiskAssessment::SCHEMA_VERSIONS.last,
      criteria_data: [
        [[1, project_id, sha.call('group-criteria')], [2, project_id, sha.call('project-criteria')]],
        [['db', 1, 3, [], 2], ['docs', 2, nil, [], 1], [nil, 2, nil, ["'name' is missing"], nil]]
      ]
    }
  end
  results = {
    changed_files_count: 4,
    assessed_files_count: 3,
    risk_level: :high,
    results_data: [
      [0, 2, 3, 'Adds a NOT NULL column to an existing table without a default.'],
      [1, 1, 1, 'Wording changes only.']
    ]
  }

  merge_request = MergeRequest.order(:id).first
  next warn "\nSkipping merge_requests_risk_assessments seeds: no merge request available" unless merge_request

  risk_assessments = {
    running: {},
    failed: { status: MergeRequests::RiskAssessmentStatus.values[:failed], failure_reason: :session_failed },
    completed: { status: MergeRequests::RiskAssessmentStatus.values[:completed], completed_at: Time.current, **results }
  }

  risk_assessments.each do |label, run_attributes|
    patch_id_sha = sha.call("patch-#{label}")

    if MergeRequests::RiskAssessment.where(merge_request: merge_request, patch_id_sha: patch_id_sha).exists?
      puts "\nmerge_requests_risk_assessments (#{label}): already seeded"
      next
    end

    MergeRequests::RiskAssessment.create!(**attributes.call(merge_request), patch_id_sha: patch_id_sha,
      **run_attributes)

    puts "\nmerge_requests_risk_assessments (#{label}): inserted 1 risk assessment"
  end

  merged = MergeRequest.with_state(:merged).joins(:metrics)
    .where.not(merge_request_metrics: { merged_at: nil }).order(:id).first
  next warn "\nSkipping merge_requests_final_risk_assessments seeds: no merged merge request available" unless merged

  merged_at = merged.metrics.merged_at

  if MergeRequests::FinalRiskAssessment.where(merge_request_id: merged.id, merged_at: merged_at).exists?
    puts "\nmerge_requests_final_risk_assessments: already seeded"
    next
  end

  MergeRequests::FinalRiskAssessment.create!(**attributes.call(merged), patch_id_sha: sha.call('patch-final'),
    merged_at: merged_at, assessed_at: merged_at, **results)

  puts "\nmerge_requests_final_risk_assessments: inserted 1 assessment"
end
