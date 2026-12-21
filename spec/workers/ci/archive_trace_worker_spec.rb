# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ci::ArchiveTraceWorker, feature_category: :continuous_integration do
  it_behaves_like 'an idempotent worker' do
    let(:job) { create(:ci_build, :success, :trace_live) }
    let(:job_args) { [job.id] }
  end

  it 'has a concurrency limit' do
    expect(described_class.get_max_concurrency_limit_percentage).to eq(0.6)
  end

  it_behaves_like 'a worker with a concurrency limit scope',
    type: :root_namespace, max_percentage: 0.15,
    feature_flag: :ci_pipeline_execution_concurrency_limit_scope_wave_three

  describe '#perform' do
    subject(:perform_worker) { described_class.new.perform(job&.id) }

    context 'when job is found' do
      let(:job) { create(:ci_build, :trace_live) }

      it 'executes service' do
        expect_next_instance_of(Ci::ArchiveTraceService) do |instance|
          expect(instance).to receive(:execute).with(job, anything)
        end

        perform_worker
      end

      it 'has preloaded the arguments for archiving' do
        expect_next_instance_of(Ci::ArchiveTraceService) do |instance|
          expect(instance).to receive(:execute) do |job|
            expect(job.association(:project)).to be_loaded
            expect(job.association(:pending_state)).to be_loaded
          end
        end

        perform_worker
      end
    end

    context 'when job is not found' do
      let(:job) { nil }

      it 'does not execute service' do
        expect(Ci::ArchiveTraceService).not_to receive(:new)

        perform_worker
      end
    end
  end
end
