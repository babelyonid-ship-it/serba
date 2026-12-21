# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Security::RelatedPipelineScansFinder, :request_store, feature_category: :vulnerability_management do
  include Security::AgenticAnalyzerScanHelpers

  include_context 'with bl_security enabled for the instance'

  let_it_be(:project) { create(:project, :repository) }
  let_it_be_with_refind(:merge_request) { create(:merge_request, source_project: project, target_project: project) }
  let_it_be(:sha) { merge_request.diff_head_sha }

  let_it_be(:head_pipeline) do
    create(:ci_pipeline, :success, project: project, sha: sha, source: :merge_request_event,
      merge_request: merge_request, merge_requests_as_head_pipeline: [merge_request])
  end

  subject(:scans) { described_class.new(head_pipeline).execute }

  context 'when no pipeline has security scans' do
    it { is_expected.to be_empty }
  end

  context 'when the head pipeline has a security scan' do
    let_it_be(:scan) do
      create(:security_scan, :latest_successful, scan_type: :sast, pipeline: head_pipeline, project: project)
    end

    it { is_expected.to contain_exactly(scan) }
  end

  context 'when a branch pipeline on the same sha has a security scan' do
    let_it_be(:branch_pipeline) { create(:ci_pipeline, :success, project: project, sha: sha, source: :push) }
    let_it_be(:scan) do
      create(:security_scan, :latest_successful, scan_type: :sast, pipeline: branch_pipeline, project: project)
    end

    it { is_expected.to contain_exactly(scan) }
  end

  context 'when only an agentic analyzer workload pipeline has a security scan' do
    it 'includes the agentic scan' do
      agentic_pipeline = create_agentic_scan_pipeline(sha: sha)

      expect(scans.map(&:pipeline_id)).to eq([agentic_pipeline.id])
    end
  end

  context 'when the only scan is of a type that the Security scan section does not list' do
    let_it_be(:branch_pipeline) { create(:ci_pipeline, :success, project: project, sha: sha, source: :push) }

    %i[cluster_image_scanning sarif].each do |scan_type|
      it "ignores #{scan_type} scans" do
        create(:security_scan, :latest_successful, scan_type: scan_type, pipeline: branch_pipeline, project: project)

        expect(scans).to be_empty
      end
    end
  end

  context 'when only a pipeline of another merge request has a security scan' do
    let_it_be(:other_merge_request) do
      create(:merge_request, source_project: project, target_project: project,
        source_branch: 'improve/awesome', target_branch: 'feature')
    end

    it 'is empty' do
      other_pipeline = create(:ci_pipeline, :success, project: project, sha: sha, source: :merge_request_event,
        merge_request: other_merge_request)
      create(:security_scan, :latest_successful, scan_type: :sast, pipeline: other_pipeline, project: project)

      expect(scans).to be_empty
    end
  end

  describe '#exists?' do
    subject { described_class.new(head_pipeline).exists? }

    it { is_expected.to be(false) }

    context 'when the head pipeline has a security scan' do
      before do
        create(:security_scan, :latest_successful, scan_type: :sast, pipeline: head_pipeline, project: project)
      end

      it { is_expected.to be(true) }
    end

    context 'when a related pipeline has a security scan' do
      before do
        branch_pipeline = create(:ci_pipeline, :success, project: project, sha: sha, source: :push)
        create(:security_scan, :latest_successful, scan_type: :sast, pipeline: branch_pipeline, project: project)
      end

      it 'does not look up the agentic pipelines' do
        expect(Security::AgenticAnalyzer).not_to receive(:scan_pipeline_ids_for_pipeline)

        expect(described_class.new(head_pipeline).exists?).to be(true)
      end
    end

    context 'when only an agentic analyzer pipeline has a security scan' do
      it 'looks up the agentic pipelines after the related pipelines find no scan' do
        create_agentic_scan_pipeline(sha: sha)

        expect(Security::RelatedPipelinesFinder)
          .to receive(:cached_ci_and_security_orchestration_pipeline_ids).with(head_pipeline).ordered.and_call_original
        expect(Security::AgenticAnalyzer)
          .to receive(:scan_pipeline_ids_for_pipeline).with(head_pipeline).ordered.and_call_original

        expect(described_class.new(head_pipeline).exists?).to be(true)
      end
    end
  end
end
