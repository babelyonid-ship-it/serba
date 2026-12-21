# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Namespaces::UpdateRootStatisticsWorker, feature_category: :source_code_management do
  let_it_be(:namespace) { create(:namespace) }
  let_it_be(:old_root) { create(:group) }
  let_it_be(:new_root) { create(:group) }

  let(:event) do
    Projects::ProjectDeletedEvent.new(data: { project_id: 1, namespace_id: namespace.id, root_namespace_id: 1 })
  end

  subject(:consume) { consume_event(subscriber: described_class, event: event) }

  it_behaves_like 'subscribes to event'

  it 'enqueues ScheduleAggregationWorker' do
    expect(Namespaces::ScheduleAggregationWorker).to receive(:schedule_for).with(namespace)

    consume
  end

  context 'when the namespace does not exist' do
    let(:event) do
      Projects::ProjectDeletedEvent.new(data: { project_id: 1, namespace_id: non_existing_record_id })
    end

    it 'does not enqueue ScheduleAggregationWorker' do
      expect(Namespaces::ScheduleAggregationWorker).not_to receive(:schedule_for)

      consume
    end
  end

  context 'when a group moves to another root' do
    let(:event) do
      Groups::GroupTransferedEvent.new(
        data: {
          group_id: non_existing_record_id,
          old_root_namespace_id: old_root.id,
          new_root_namespace_id: new_root.id
        }
      )
    end

    it_behaves_like 'subscribes to event'
  end

  context 'when a group moves inside its root' do
    let(:event) do
      Groups::GroupTransferedEvent.new(
        data: {
          group_id: non_existing_record_id,
          old_root_namespace_id: old_root.id,
          new_root_namespace_id: old_root.id
        }
      )
    end

    it_behaves_like 'ignores the published event'
  end

  context 'when a project moves to another root' do
    let(:event) do
      Projects::ProjectTransferedEvent.new(
        data: {
          project_id: non_existing_record_id,
          old_namespace_id: old_root.id,
          old_root_namespace_id: old_root.id,
          new_namespace_id: new_root.id,
          new_root_namespace_id: new_root.id
        }
      )
    end

    it_behaves_like 'subscribes to event'

    it 'enqueues ScheduleAggregationWorker for both roots' do
      expect(Namespaces::ScheduleAggregationWorker).to receive(:schedule_for).with(old_root)
      expect(Namespaces::ScheduleAggregationWorker).to receive(:schedule_for).with(new_root)

      consume
    end
  end

  context 'when a project moves inside its root' do
    let(:event) do
      Projects::ProjectTransferedEvent.new(
        data: {
          project_id: non_existing_record_id,
          old_namespace_id: old_root.id,
          old_root_namespace_id: old_root.id,
          new_namespace_id: old_root.id,
          new_root_namespace_id: old_root.id
        }
      )
    end

    it_behaves_like 'ignores the published event'
  end

  describe 'a subgroup transfer while an aggregation job is pending',
    :clean_gitlab_redis_shared_state, :clean_gitlab_redis_queues_metadata do
    let_it_be(:user) { create(:user) }
    let_it_be(:source_root) { create(:group, owners: user) }
    let_it_be(:target_root) { create(:group, owners: user) }
    let(:subgroup) { create(:group, parent: source_root) }

    it 'refreshes the totals of both roots', :aggregate_failures do
      create(:namespace_statistics, namespace: subgroup).update!(dependency_proxy_size: 20)

      expect(Namespaces::ScheduleAggregationWorker.jobs.pluck('args')).to eq([[source_root.id]])

      Groups::TransferService.new(subgroup, user).execute(target_root)

      described_class.drain
      Namespaces::ScheduleAggregationWorker.drain
      Namespaces::RootStatisticsWorker.drain

      expect(source_root.reload.root_storage_statistics.dependency_proxy_size).to eq(0)
      expect(target_root.reload.root_storage_statistics.dependency_proxy_size).to eq(20)
    end
  end
end
