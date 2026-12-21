# frozen_string_literal: true

require 'spec_helper'

RSpec.describe ObjectPool::CreateWorker, feature_category: :source_code_management do
  let(:pool) { create(:pool_repository, :scheduled) }

  subject(:worker) { described_class.new }

  describe '#perform' do
    context 'when the pool creation is successful', :skip_gitaly_mvcc do
      it 'marks the pool as ready' do
        worker.perform(pool.id)

        expect(pool.reload).to be_ready
      end
    end

    context 'when a the pool already exists', :skip_gitaly_mvcc do
      before do
        pool.create_object_pool
      end

      it 'marks the pool as ready' do
        worker.perform(pool.id)

        expect(pool.reload).to be_ready
      end
    end

    context 'when the server raises an unknown error' do
      before do
        allow(PoolRepository).to receive(:find_by_id).with(pool.id).and_return(pool)
        allow(pool).to receive(:create_object_pool).and_raise(GRPC::Internal)
      end

      it 'marks the pool as failed' do
        expect do
          worker.perform(pool.id)
        end.to raise_error(GRPC::Internal)

        expect(pool.reload).to be_failed
      end
    end

    context 'when the pool creation failed before', :skip_gitaly_mvcc do
      let(:pool) { create(:pool_repository, :failed) }

      it 'deletes the pool first' do
        allow(PoolRepository).to receive(:find_by_id).with(pool.id).and_return(pool)
        expect(pool).to receive(:delete_object_pool)

        worker.perform(pool.id)

        expect(pool.reload).to be_ready
      end
    end
  end
end
