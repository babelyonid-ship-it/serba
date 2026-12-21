# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Mcp::MembershipEventCacheResetWorker, feature_category: :mcp_server do
  let_it_be(:group) { create(:group) }
  let_it_be(:project) { create(:project, group: group) }
  let_it_be(:sub_group) { create(:group, parent: group) }

  let_it_be(:group_member) { create(:group_member, group: group, user: create(:user)) }
  let_it_be(:sub_group_member) { create(:group_member, group: sub_group, user: create(:user)) }
  let_it_be(:project_member) { create(:project_member, project: project, user: create(:user)) }

  let(:user_ids) { [group_member.user_id, sub_group_member.user_id, project_member.user_id] }

  it_behaves_like 'worker with data consistency', described_class, data_consistency: :delayed

  it 'reschedules a deduplicated job once' do
    expect(described_class.get_deduplicate_strategy).to eq(:until_executed)
    expect(described_class.get_deduplication_options).to include(if_deduplicated: :reschedule_once)
  end

  it 'does not defer on the members table health signal' do
    expect(described_class.defer_on_database_health_signal?).to be(false)
  end

  it 'does not use the settings worker concurrency limit' do
    expect(described_class.configured_concurrency_limit).to be_nil
    expect(Mcp::NamespaceAccessCacheResetWorker.configured_concurrency_limit).to eq(10)
  end

  context 'when group MCP settings change' do
    let(:event) { Mcp::ServerSettingsChangedEvent.new(data: { group_id: group.id }) }

    it_behaves_like 'ignores the published event'
  end

  context 'with direct membership events', :use_clean_rails_redis_caching do
    before do
      stub_saas_features(mcp_server_saas_only: true)
    end

    let(:user) { group_member.user }
    let(:cache_keys) do
      %w[group_with_mcp_server_enabled root_group_ids].map { |key| ['users', user.id, key] }
    end

    shared_examples 'clears direct member caches' do
      it_behaves_like 'subscribes to event'

      context 'when the SaaS feature is unavailable' do
        before do
          stub_saas_features(mcp_server_saas_only: false)
        end

        it_behaves_like 'ignores the published event'
      end

      context 'when mcp_clear_cache_on_membership_events is disabled' do
        before do
          stub_feature_flags(mcp_clear_cache_on_membership_events: false)
        end

        it_behaves_like 'ignores the published event'
      end

      it 'removes stale MCP admission and root IDs without clearing another user' do
        cache_keys.each { |key| Rails.cache.write(key, false) }
        other_key = ['users', project_member.user_id, 'group_with_mcp_server_enabled']
        Rails.cache.write(other_key, true)

        consume_event(subscriber: described_class, event: event)

        expect(cache_keys.map { |key| Rails.cache.exist?(key) }).to match_array([false, false])
        expect(Rails.cache.read(other_key)).to be(true)
      end
    end

    context 'when a member is added' do
      let(:event) do
        Members::AddedCloudEvent.build(source: group, current_user: user, invited_user_ids: [user.id])
      end

      it_behaves_like 'clears direct member caches'

      context 'with more users than one slice' do
        let(:event) do
          Members::AddedCloudEvent.build(source: group, current_user: user, invited_user_ids: user_ids)
        end

        before do
          stub_const("#{described_class}::CACHE_RESET_BATCH_SIZE", 2)
        end

        it 'clears users in bounded slices' do
          expect(Ai::UserAuthorizer).to receive(:clear_group_with_mcp_server_enabled_cache)
            .with(user_ids.first(2)).ordered.and_call_original
          expect(Ai::UserAuthorizer).to receive(:clear_group_with_mcp_server_enabled_cache)
            .with(user_ids.last(1)).ordered.and_call_original

          consume_event(subscriber: described_class, event: event)
        end
      end
    end

    context 'when a membership is updated' do
      let(:event) { Members::UpdatedCloudEvent.build(source: group, current_user: user, user_ids: [user.id]) }

      it 'does not enqueue a cache reset' do
        expect { Gitlab::EventStore.publish(event) }.not_to change { described_class.jobs.size }
      end

      it 'preserves MCP admission and root IDs if the worker receives the update directly' do
        Rails.cache.write(cache_keys.first, true)
        Rails.cache.write(cache_keys.last, [group.id])

        consume_event(subscriber: described_class, event: event)

        expect(cache_keys.map { |key| Rails.cache.read(key) }).to eq([true, [group.id]])
      end
    end

    context 'when an invitation is accepted' do
      let(:event) do
        Members::AcceptedInviteCloudEvent.build(
          source: group, current_user: user, user_id: user.id, member_id: group_member.id
        )
      end

      it_behaves_like 'clears direct member caches'
    end

    context 'when a member is destroyed' do
      let(:event) do
        Members::DestroyedCloudEvent.build(
          source: group, current_user: nil, user_id: user.id, root_namespace_id: group.id
        )
      end

      it_behaves_like 'clears direct member caches'
    end

    context 'when a removed invitation has no user' do
      let(:event) do
        Members::DestroyedCloudEvent.build(
          source: group, current_user: nil, user_id: nil, root_namespace_id: group.id
        )
      end

      it 'does not clear any user caches' do
        expect(Ai::UserAuthorizer).not_to receive(:clear_group_with_mcp_server_enabled_cache)

        consume_event(subscriber: described_class, event: event)
      end
    end

    context 'with events from the membership lifecycle' do
      let_it_be(:owner) { create(:user) }
      let_it_be_with_reload(:user) { create(:user) }
      let_it_be(:membership_group) { create(:group, :public, owners: owner) }

      def cache_stale_access(value)
        cache_keys.each { |key| Rails.cache.write(key, value) }
      end

      def expect_caches_cleared
        described_class.drain
        expect(cache_keys.map { |key| Rails.cache.exist?(key) }).to match_array([false, false])
      end

      it 'asynchronously clears a denial recached after adding a direct member', :aggregate_failures do
        result = Members::CreateService.new(owner, source: membership_group, user_id: user.id,
          access_level: Gitlab::Access::DEVELOPER, invite_source: '_invite_source_').execute

        expect(result[:status]).to eq(:success)
        expect(membership_group.members.find_by(user_id: user.id)).to be_present

        cache_stale_access(false)
        expect_caches_cleared
      end

      it 'asynchronously clears a denial recached after accepting an invitation', :aggregate_failures do
        member = create(:group_member, :invited, group: membership_group, invite_email: user.email)

        result = Members::AcceptInviteService.new(user, member: member).execute

        expect(result).to be_success

        cache_stale_access(false)
        expect_caches_cleared
      end

      it 'clears cached admission when a direct member is destroyed', :aggregate_failures do
        member = create(:group_member, group: membership_group, user: user)
        cache_stale_access(true)

        Members::DestroyService.new(member, current_user: owner).execute

        expect(member).to be_destroyed
        expect_caches_cleared
      end

      it 'clears cached admission when expiry removes a direct member', :aggregate_failures do
        member = create(:group_member, group: membership_group, user: user, expires_at: 1.day.from_now)
        cache_stale_access(true)

        travel_to(3.days.from_now) { RemoveExpiredMembersWorker.new.perform }

        expect(Member.find_by_id(member.id)).to be_nil
        expect_caches_cleared
      end

      context 'when mcp_clear_cache_on_membership_events is disabled' do
        before do
          stub_feature_flags(mcp_clear_cache_on_membership_events: false)
        end

        it 'does not enqueue a cache reset worker when a direct member is destroyed', :aggregate_failures do
          member = create(:group_member, group: membership_group, user: user)
          cache_stale_access(true)

          expect { Members::DestroyService.new(member, current_user: owner).execute }
            .not_to change { described_class.jobs.size }

          expect(member).to be_destroyed
          expect(cache_keys.map { |key| Rails.cache.exist?(key) }).to match_array([true, true])
        end
      end
    end
  end

  [ProjectAuthorizations::AuthorizationsAddedEvent,
    ProjectAuthorizations::AuthorizationsRemovedEvent].each do |event_class|
    context "with #{event_class}", :use_clean_rails_redis_caching do
      before do
        stub_saas_features(mcp_server_saas_only: true)
        # Avoid unrelated subscriber CrossSlotError under :use_clean_rails_redis_caching + :sidekiq_inline.
        allow(Search::ExpireFinderCacheWorker).to receive(:perform_async)
      end

      let(:cache_names) { %w[group_with_mcp_server_enabled root_group_ids] }
      let(:event) { event_class.new(data: { user_ids: user_ids, project_id: project.id }) }
      let(:cache_keys) do
        user_ids.flat_map do |id|
          cache_names.map { |key| ['users', id, key] }
        end
      end

      it_behaves_like 'subscribes to event'

      it 'clears stale refilled keys for every user after authorization refresh' do
        cache_keys.each { |key| Rails.cache.write(key, false) }

        consume_event(subscriber: described_class, event: event)

        expect(cache_keys.map { |key| Rails.cache.exist?(key) }).to all(be(false))
      end

      context 'when the SaaS feature is unavailable' do
        before do
          stub_saas_features(mcp_server_saas_only: false)
        end

        it_behaves_like 'ignores the published event'
      end

      context 'when mcp_clear_cache_on_membership_events is disabled' do
        before do
          stub_feature_flags(mcp_clear_cache_on_membership_events: false)
        end

        it_behaves_like 'ignores the published event'
      end
    end
  end
end
