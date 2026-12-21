# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ai::Catalog::Flows::CascadeSyncProgress, :clean_gitlab_redis_shared_state,
  feature_category: :ai_abstraction_layer do
  let(:group_id) { 10 }
  let(:user_id) { 5 }
  let(:cursor) { { current_id: 32, depth: [10, 41, 32] } }

  def progress(group = group_id, user = user_id)
    described_class.new(group, user)
  end

  def generation_ttl
    Gitlab::Redis::SharedState.with do |redis|
      redis.ttl("ai_catalog_cascade_sync_foundational_flows:#{group_id}:#{user_id}:generation")
    end
  end

  describe '#saved_cursor' do
    it 'is nil when nothing was saved' do
      expect(progress.saved_cursor).to be_nil
    end

    it 'returns the cursor saved in the current generation' do
      progress.start_new_generation
      progress.commit(cursor)

      expect(progress.saved_cursor).to eq(cursor)
    end

    it 'returns the cursor saved before any generation was started' do
      progress.commit(cursor)

      expect(progress.saved_cursor).to eq(cursor)
    end

    it 'is nil once a new generation starts' do
      progress.start_new_generation
      progress.commit(cursor)

      progress.start_new_generation

      expect(progress.saved_cursor).to be_nil
    end

    it 'is nil when the generation expired after the cursor was saved' do
      progress.start_new_generation
      progress.commit(cursor)

      Gitlab::Redis::SharedState.with do |redis|
        redis.del("ai_catalog_cascade_sync_foundational_flows:#{group_id}:#{user_id}:generation")
      end

      expect(progress.saved_cursor).to be_nil
    end

    it 'keeps each group and user apart', :aggregate_failures do
      progress.commit(cursor)

      expect(progress(group_id + 1, user_id).saved_cursor).to be_nil
      expect(progress(group_id, user_id + 1).saved_cursor).to be_nil
      expect(progress(group_id, nil).saved_cursor).to be_nil
    end
  end

  describe '#commit' do
    it 'keeps the generation it read first, so a generation started during a run applies from the next run' do
      run = progress
      run.start_new_generation
      run.saved_cursor

      progress.start_new_generation
      run.commit(cursor)

      expect(progress.saved_cursor).to be_nil
    end

    it 'renews the expiry of the generation' do
      progress.start_new_generation
      Gitlab::Redis::SharedState.with do |redis|
        redis.expire("ai_catalog_cascade_sync_foundational_flows:#{group_id}:#{user_id}:generation", 10)
      end

      expect { progress.commit(cursor) }.to change { generation_ttl }.to(described_class::TTL.to_i)
    end
  end

  describe '#generation_changed?' do
    it 'is false while no change starts a new generation', :aggregate_failures do
      run = progress
      run.saved_cursor

      expect(run.generation_changed?).to be(false)

      run.start_new_generation
      expect(progress.generation_changed?).to be(false)
    end

    it 'is true once a change starts a new generation after the run read it' do
      run = progress
      run.saved_cursor

      progress.start_new_generation

      expect(run.generation_changed?).to be(true)
    end
  end

  describe 'a deferred group sync' do
    it 'is not due until the delay has passed', :freeze_time, :aggregate_failures do
      expect(progress.group_sync_due?).to be(false)

      progress.defer_group_sync(1.hour)
      expect(progress.group_sync_due?).to be(false)

      travel(1.hour)
      expect(progress.group_sync_due?).to be(true)
    end

    it 'keeps a due time that is still in the future', :freeze_time do
      progress.defer_group_sync(1.hour)

      travel(30.minutes)
      progress.defer_group_sync(1.hour)

      travel(30.minutes)
      expect(progress.group_sync_due?).to be(true)
    end

    it 'replaces a due time that has passed', :freeze_time do
      progress.defer_group_sync(1.hour)

      travel(1.hour)
      progress.defer_group_sync(1.hour)

      expect(progress.group_sync_due?).to be(false)
    end

    it 'is kept for each group and user', :freeze_time, :aggregate_failures do
      progress.defer_group_sync(0.seconds)

      expect(progress.group_sync_due?).to be(true)
      expect(progress(group_id, 6).group_sync_due?).to be(false)
      expect(progress(11, user_id).group_sync_due?).to be(false)
    end

    it 'is no longer due once cleared' do
      progress.defer_group_sync(0.seconds)
      progress.clear_deferred_group_sync

      expect(progress.group_sync_due?).to be(false)
    end

    it 'survives finishing the walk, so a finished walk can still sync the group', :freeze_time do
      progress.defer_group_sync(0.seconds)
      progress.finish

      expect(progress.group_sync_due?).to be(true)
    end
  end

  describe '#finish' do
    it 'deletes the saved cursor' do
      progress.commit(cursor)

      progress.finish

      expect(progress.saved_cursor).to be_nil
    end
  end
end
