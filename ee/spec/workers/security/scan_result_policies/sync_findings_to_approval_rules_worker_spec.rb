# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Security::ScanResultPolicies::SyncFindingsToApprovalRulesWorker, feature_category: :security_policy_management do
  let_it_be(:sast_scan) { create(:security_scan, scan_type: :sast) }
  let_it_be(:pipeline) { sast_scan.pipeline }

  describe '#perform' do
    subject(:run_worker) { described_class.new.perform(pipeline.id) }

    let(:can_store_security_reports) { true }

    before do
      allow_next_found_instance_of(Project) do |record|
        allow(record).to receive(:can_store_security_reports?).and_return(can_store_security_reports)
      end
    end

    context 'when security reports cannot be stored for the pipeline' do
      let(:can_store_security_reports) { false }

      context 'when project does not have `any_merge_request` approval rule' do
        it 'does not call SyncFindingsToApprovalRulesService' do
          expect(Security::ScanResultPolicies::SyncFindingsToApprovalRulesService).not_to receive(:new)

          run_worker
        end
      end
    end

    context 'when security reports can be stored for the pipeline' do
      it 'calls SyncFindingsToApprovalRulesService' do
        expect_next_instance_of(Security::ScanResultPolicies::SyncFindingsToApprovalRulesService, pipeline) do |service|
          expect(service).to receive(:execute)
        end

        run_worker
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

      context 'when sync_findings_to_approval_rules_worker_concurrency_limit_scope is disabled' do
        before do
          stub_feature_flags(sync_findings_to_approval_rules_worker_concurrency_limit_scope: false)
        end

        it { is_expected.to be(false) }
      end
    end
  end
end
