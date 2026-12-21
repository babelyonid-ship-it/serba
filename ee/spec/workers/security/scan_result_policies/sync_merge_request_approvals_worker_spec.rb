# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Security::ScanResultPolicies::SyncMergeRequestApprovalsWorker, feature_category: :security_policy_management do
  let_it_be(:project) { create(:project) }
  let_it_be(:merge_request) { create(:merge_request, :with_merge_request_pipeline, source_project: project) }
  let_it_be(:pipeline) { merge_request.all_pipelines.last }

  subject(:perform) { described_class.new.perform(pipeline.id, merge_request.id) }

  describe "#perform" do
    it "updates approvals" do
      expect_next_instance_of(Security::ScanResultPolicies::UpdateApprovalsService, merge_request: merge_request,
        pipeline: pipeline) do |service|
        expect(service).to receive(:execute)
      end

      perform
    end

    context 'when pipeline does not exist' do
      subject(:perform) { described_class.new.perform(non_existing_record_id, merge_request.id) }

      it 'does not update approvals' do
        expect(Security::ScanResultPolicies::UpdateApprovalsService).not_to receive(:new)

        perform
      end
    end

    context 'when merge_request does not exist' do
      subject(:perform) { described_class.new.perform(pipeline.id, non_existing_record_id) }

      it 'does not update approvals' do
        expect(Security::ScanResultPolicies::UpdateApprovalsService).not_to receive(:new)

        perform
      end
    end
  end

  describe 'concurrency limit scope' do
    it 'caps each top-level group at half of the concurrency limit' do
      expect(described_class.get_concurrency_limit_scope).to include(type: :root_namespace, max_percentage: 0.5)
    end

    describe 'enabled lambda' do
      subject(:enabled) { described_class.get_concurrency_limit_scope[:enabled].call }

      it { is_expected.to be(true) }

      context 'when sync_merge_request_approvals_worker_concurrency_limit_scope is disabled' do
        before do
          stub_feature_flags(sync_merge_request_approvals_worker_concurrency_limit_scope: false)
        end

        it { is_expected.to be(false) }
      end
    end
  end
end
