# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Security::GeneratePolicyViolationCommentWorker, feature_category: :security_policy_management do
  include AfterNextHelpers

  it 'has until_executed deduplication with reschedule_once', :aggregate_failures do
    expect(described_class.get_deduplicate_strategy).to eq(:until_executed)
    expect(described_class.get_deduplication_options).to include({ if_deduplicated: :reschedule_once })
  end

  describe '#perform' do
    let_it_be(:project) { create(:project) }
    let_it_be(:merge_request) { create(:merge_request, :skip_diff_creation, source_project: project) }

    subject(:worker) { described_class.new }

    it_behaves_like 'an idempotent worker' do
      let(:job_args) { [merge_request.id] }
    end

    it 'calls Security::ScanResultPolicies::GeneratePolicyViolationCommentService#execute' do
      expect_next(Security::ScanResultPolicies::GeneratePolicyViolationCommentService, merge_request)
        .to receive(:execute).and_return(ServiceResponse.success)

      worker.perform(merge_request.id)
    end

    context 'with a non-existing merge request' do
      it 'does nothing' do
        expect(Security::ScanResultPolicies::GeneratePolicyViolationCommentService).not_to receive(:new)

        worker.perform(non_existing_record_id)
      end
    end

    context 'when the service returns an error' do
      before do
        allow_next_instance_of(Security::ScanResultPolicies::GeneratePolicyViolationCommentService) do |service|
          allow(service).to receive(:execute).and_return(ServiceResponse.error(message: %w[error1 error2]))
        end
      end

      it 'logs the error' do
        expect(Sidekiq.logger).to receive(:warn).with(hash_including(
          'class' => 'Security::GeneratePolicyViolationCommentWorker',
          'merge_request_id' => merge_request.id,
          'message' => 'error1, error2'
        ))

        worker.perform(merge_request.id)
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

      context 'when generate_policy_violation_comment_worker_concurrency_limit_scope is disabled' do
        before do
          stub_feature_flags(generate_policy_violation_comment_worker_concurrency_limit_scope: false)
        end

        it { is_expected.to be(false) }
      end
    end
  end
end
