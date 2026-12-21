# frozen_string_literal: true

require 'spec_helper'

RSpec.describe MergeRequests::RiskAssessments::StoreFinalWorker, feature_category: :dap_code_review do
  let_it_be(:merge_request) { create(:merge_request) }

  let(:event) { ::MergeRequests::MergedEvent.new(data: { merge_request_id: merge_request.id }) }

  it_behaves_like 'subscribes to event' do
    before do
      create(:merge_requests_risk_assessment, merge_request: merge_request)
    end
  end

  describe '.dispatch?' do
    it 'is true only when the merge request has a risk assessment', :aggregate_failures do
      expect(described_class.dispatch?(event)).to be(false)

      create(:merge_requests_risk_assessment, merge_request: merge_request)

      expect(described_class.dispatch?(event)).to be(true)
    end

    it 'runs one query when the merge request has no risk assessment', :aggregate_failures do
      recorder = ActiveRecord::QueryRecorder.new { expect(described_class.dispatch?(event)).to be(false) }

      expect(recorder.count).to eq(1)
      expect(recorder.log.first).to include('"p_merge_requests_risk_assessments"', '"partition_month" BETWEEN')
    end

    it 'is false when the merge request no longer exists' do
      risk_assessment = create(:merge_requests_risk_assessment)
      MergeRequest.id_in(risk_assessment.merge_request_id).delete_all
      event = ::MergeRequests::MergedEvent.new(data: { merge_request_id: risk_assessment.merge_request_id })

      expect(described_class.dispatch?(event)).to be(false)
    end

    context 'when the feature flag is enabled for another top-level group only' do
      before do
        stub_feature_flags(duo_mr_risk_assessment: create(:group))
      end

      it 'is false' do
        create(:merge_requests_risk_assessment, merge_request: merge_request)

        expect(described_class.dispatch?(event)).to be(false)
      end
    end

    context 'when the feature flag is enabled for the top-level group of the project' do
      before do
        stub_feature_flags(duo_mr_risk_assessment: merge_request.project.root_ancestor)
      end

      it 'is true when the merge request has a risk assessment' do
        create(:merge_requests_risk_assessment, merge_request: merge_request)

        expect(described_class.dispatch?(event)).to be(true)
      end
    end
  end

  describe '#handle_event' do
    it 'stores the final risk assessment of the merge request and logs the outcome' do
      worker = described_class.new
      response = ServiceResponse.error(message: 'No completed risk assessment of the merged diff')

      expect_next_instance_of(MergeRequests::RiskAssessments::StoreFinalService, merge_request) do |service|
        expect(service).to receive(:execute).and_return(response)
      end
      expect(worker).to receive(:log_extra_metadata_on_done).with(:merge_request_id, merge_request.id)
      expect(worker).to receive(:log_extra_metadata_on_done).with(:status, 'error')
      expect(worker).to receive(:log_extra_metadata_on_done)
        .with(:message, 'No completed risk assessment of the merged diff')

      worker.handle_event(event)
    end

    context 'when the merge request no longer exists' do
      let(:event) { ::MergeRequests::MergedEvent.new(data: { merge_request_id: non_existing_record_id }) }

      it 'does nothing' do
        expect(MergeRequests::RiskAssessments::StoreFinalService).not_to receive(:new)

        described_class.new.handle_event(event)
      end
    end
  end
end
