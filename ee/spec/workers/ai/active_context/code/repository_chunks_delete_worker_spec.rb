# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ai::ActiveContext::Code::RepositoryChunksDeleteWorker, :with_active_context_adapter_reset, feature_category: :semantic_code_search do
  let(:worker) { described_class.new }

  it_behaves_like 'active_context pause-controlled worker' do
    let(:worker_params) { [123] }
  end

  describe '#perform' do
    let_it_be_with_reload(:repository) { create(:ai_active_context_code_repository, state: :failed) }
    let(:logger) { instance_double(::Gitlab::ActiveContext::Logger, info: nil) }

    before do
      allow(::ActiveContext::Config).to receive(:logger).and_return(logger)
      allow(::Ai::ActiveContext::Collections::Code).to receive(:indexing?).and_return(true)
      allow(Ai::ActiveContext::Code::Deleter).to receive(:run!)
    end

    context 'with a failed repository' do
      it 'calls Deleter.run! and keeps the repository failed' do
        expect(logger).to receive(:info).with({
          'class_name' => described_class.name,
          'message' => 'Chunks deletion started',
          'ai_active_context_code_repository_id' => repository.id,
          'gl_project_id' => repository.project_id,
          'gl_organization_id' => repository.project.organization_id
        })
        expect(logger).to receive(:info).with({
          'class_name' => described_class.name,
          'message' => 'Chunks deletion done',
          'ai_active_context_code_repository_id' => repository.id,
          'gl_project_id' => repository.project_id,
          'gl_organization_id' => repository.project.organization_id
        })

        worker.perform(repository.id)

        expect(Ai::ActiveContext::Code::Deleter).to have_received(:run!).with(repository)
        expect(repository.reload.state).to eq('failed')
      end
    end

    context 'when the project has been deleted' do
      before do
        repository.project.destroy!
      end

      it 'still calls Deleter.run! and logs without an organization' do
        expect(logger).to receive(:info).with(hash_including(
          'message' => 'Chunks deletion started', 'gl_organization_id' => nil
        ))
        expect(logger).to receive(:info).with(hash_including(
          'message' => 'Chunks deletion done', 'gl_organization_id' => nil
        ))

        worker.perform(repository.id)

        expect(Ai::ActiveContext::Code::Deleter).to have_received(:run!).with(repository)
      end
    end

    context 'with a repository that is not failed' do
      before do
        repository.ready!
      end

      it 'does not call Deleter.run!' do
        worker.perform(repository.id)

        expect(Ai::ActiveContext::Code::Deleter).not_to have_received(:run!)
      end
    end

    context 'with a non-existent repository' do
      it 'does not call Deleter.run!' do
        worker.perform(non_existing_record_id)

        expect(Ai::ActiveContext::Code::Deleter).not_to have_received(:run!)
      end
    end

    context 'when indexing is disabled' do
      before do
        allow(::Ai::ActiveContext::Collections::Code).to receive(:indexing?).and_return(false)
      end

      it 'does not call Deleter.run!' do
        worker.perform(repository.id)

        expect(Ai::ActiveContext::Code::Deleter).not_to have_received(:run!)
      end
    end

    context 'when the lock is taken' do
      let(:lease_key) { "Ai::ActiveContext::Code::RepositoryChunksDeleteWorker/#{repository.id}" }

      it 'schedules a new job' do
        expect(worker).to receive(:in_lock)
          .with(lease_key,
            ttl: described_class::LEASE_TTL,
            retries: described_class::LEASE_RETRIES,
            sleep_sec: described_class::LEASE_TRY_AFTER)
          .and_raise(Gitlab::ExclusiveLeaseHelpers::FailedToObtainLockError)

        expect(described_class).to receive(:perform_in)
          .with(described_class::RETRY_IN_IF_LOCKED, repository.id)

        worker.perform(repository.id)
      end
    end
  end
end
