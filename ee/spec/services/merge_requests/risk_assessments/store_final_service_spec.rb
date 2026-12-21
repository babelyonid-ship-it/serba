# frozen_string_literal: true

require 'spec_helper'

RSpec.describe MergeRequests::RiskAssessments::StoreFinalService, feature_category: :dap_code_review do
  let_it_be(:patch_id_sha) { Digest::SHA256.hexdigest('merged diff') }
  let_it_be_with_reload(:merge_request) { create(:merge_request, :merged_last_month) }
  let_it_be_with_reload(:risk_assessment) do
    create(:merge_requests_risk_assessment, :completed, merge_request: merge_request, patch_id_sha: patch_id_sha)
  end

  subject(:execute) { described_class.new(merge_request).execute }

  before_all do
    MergeRequestDiff.where(merge_request_id: merge_request.id).update_all(patch_id_sha: patch_id_sha)
  end

  it 'copies the completed risk assessment of the merged diff', :aggregate_failures do
    expect { execute }.to change { MergeRequests::FinalRiskAssessment.count }.by(1)

    expect(execute).to be_success
    expect(MergeRequests::FinalRiskAssessment.find_by(merge_request_id: merge_request.id)).to have_attributes(
      project_id: risk_assessment.project_id,
      merged_at: merge_request.metrics.merged_at,
      assessed_at: be_like_time(risk_assessment.completed_at),
      risk_level: 'high',
      changed_files_count: 2,
      assessed_files_count: 1,
      schema_version: 1,
      head_sha: risk_assessment.head_sha,
      patch_id_sha: patch_id_sha,
      criteria_digest: risk_assessment.criteria_digest,
      criteria: risk_assessment.criteria,
      results: risk_assessment.results
    )
  end

  it 'copies the latest of two completed risk assessments of the merged diff' do
    latest = create(:merge_requests_risk_assessment, :completed, merge_request: merge_request,
      patch_id_sha: patch_id_sha, criteria_digest: Digest::SHA256.hexdigest('later criteria'),
      completed_at: 1.minute.from_now)

    execute

    expect(MergeRequests::FinalRiskAssessment.find_by(merge_request_id: merge_request.id).criteria_digest)
      .to eq(latest.criteria_digest)
  end

  it 'succeeds without a second copy when the final risk assessment exists', :aggregate_failures do
    execute

    expect(described_class.new(merge_request).execute).to be_success
    expect(MergeRequests::FinalRiskAssessment.count).to eq(1)
  end

  context 'when the completed risk assessment is of another diff' do
    before do
      MergeRequestDiff.where(merge_request_id: merge_request.id)
        .update_all(patch_id_sha: Digest::SHA256.hexdigest('other diff'))
    end

    it 'copies nothing' do
      expect { expect(execute).to be_error }.not_to change { MergeRequests::FinalRiskAssessment.count }
    end
  end

  context 'when the risk assessment of the merged diff is not completed' do
    before do
      risk_assessment.update_columns(
        status: MergeRequests::RiskAssessmentStatus.values[:failed],
        failure_reason: :session_failed
      )
    end

    it 'copies nothing' do
      expect { expect(execute).to be_error }.not_to change { MergeRequests::FinalRiskAssessment.count }
    end
  end

  context 'when the merged diff has no patch ID' do
    before do
      MergeRequestDiff.where(merge_request_id: merge_request.id).update_all(patch_id_sha: nil)
    end

    it 'copies nothing' do
      expect { expect(execute).to be_error }.not_to change { MergeRequests::FinalRiskAssessment.count }
    end
  end

  context 'when the merge request has no metrics' do
    before do
      allow(merge_request).to receive(:metrics).and_return(nil)
    end

    it 'copies nothing' do
      expect { expect(execute).to have_attributes(error?: true, message: 'Merge request has no merge time') }
        .not_to change { MergeRequests::FinalRiskAssessment.count }
    end
  end

  context 'when the merge request is not merged' do
    before do
      merge_request.update_column(:state_id, MergeRequest.available_states[:opened])
    end

    it 'copies nothing' do
      expect { expect(execute).to have_attributes(error?: true, message: 'Merge request is not merged') }
        .not_to change { MergeRequests::FinalRiskAssessment.count }
    end
  end

  context 'when the merge request has no merge time' do
    before do
      merge_request.metrics.update_column(:merged_at, nil)
    end

    it 'copies nothing' do
      expect { expect(execute).to have_attributes(error?: true, message: 'Merge request has no merge time') }
        .not_to change { MergeRequests::FinalRiskAssessment.count }
    end
  end
end
