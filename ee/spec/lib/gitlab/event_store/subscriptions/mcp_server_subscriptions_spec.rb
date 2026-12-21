# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::EventStore::Subscriptions::McpServerSubscriptions, feature_category: :mcp_server do
  let(:store) do
    Gitlab::EventStore::Store.new do |store|
      described_class.new(store).register
    end
  end

  let_it_be(:group) { create(:group) }
  let_it_be(:user) { create(:user) }
  let_it_be(:project) { create(:project, group: group) }

  let(:membership_worker) { Mcp::MembershipEventCacheResetWorker }
  let(:settings_worker) { Mcp::NamespaceAccessCacheResetWorker }

  describe 'MCP server setting changes' do
    let(:event) { Mcp::ServerSettingsChangedEvent.new(data: { group_id: group.id }) }

    it 'enqueues the settings worker only', :aggregate_failures do
      expect(settings_worker).to receive(:perform_async)
      expect(membership_worker).not_to receive(:perform_async)

      store.publish(event)
    end

    context 'when mcp_clear_cache_on_membership_events is disabled' do
      before do
        stub_feature_flags(mcp_clear_cache_on_membership_events: false)
      end

      it 'still enqueues the settings worker only', :aggregate_failures do
        expect(settings_worker).to receive(:perform_async)
        expect(membership_worker).not_to receive(:perform_async)

        store.publish(event)
      end
    end
  end

  describe 'membership events' do
    before do
      stub_saas_features(mcp_server_saas_only: true)
    end

    shared_examples 'enqueues the membership worker only' do
      it 'enqueues the membership cache reset worker', :aggregate_failures do
        expect(membership_worker).to receive(:perform_async)
        expect(settings_worker).not_to receive(:perform_async)

        store.publish(event)
      end

      context 'when the SaaS feature is unavailable' do
        before do
          stub_saas_features(mcp_server_saas_only: false)
        end

        it 'does not enqueue a cache reset worker', :aggregate_failures do
          expect(membership_worker).not_to receive(:perform_async)
          expect(settings_worker).not_to receive(:perform_async)

          store.publish(event)
        end
      end

      context 'when mcp_clear_cache_on_membership_events is disabled' do
        before do
          stub_feature_flags(mcp_clear_cache_on_membership_events: false)
        end

        it 'does not enqueue a cache reset worker', :aggregate_failures do
          expect(membership_worker).not_to receive(:perform_async)
          expect(settings_worker).not_to receive(:perform_async)

          store.publish(event)
        end
      end
    end

    context 'when a member is added' do
      let(:event) do
        Members::AddedCloudEvent.build(source: group, current_user: user, invited_user_ids: [user.id])
      end

      it_behaves_like 'enqueues the membership worker only'
    end

    context 'when an invitation is accepted' do
      let(:event) do
        Members::AcceptedInviteCloudEvent.build(
          source: group, current_user: user, user_id: user.id, member_id: non_existing_record_id
        )
      end

      it_behaves_like 'enqueues the membership worker only'
    end

    context 'when a member is destroyed' do
      let(:event) do
        Members::DestroyedCloudEvent.build(
          source: group, current_user: nil, user_id: user.id, root_namespace_id: group.id
        )
      end

      it_behaves_like 'enqueues the membership worker only'
    end

    [ProjectAuthorizations::AuthorizationsAddedEvent,
      ProjectAuthorizations::AuthorizationsRemovedEvent].each do |event_class|
      context "with #{event_class}" do
        let(:event) { event_class.new(data: { user_ids: [user.id], project_id: project.id }) }

        it_behaves_like 'enqueues the membership worker only'
      end
    end
  end
end
