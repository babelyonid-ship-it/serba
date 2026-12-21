# frozen_string_literal: true

module Mcp
  class MembershipEventCacheResetWorker # rubocop:disable Sidekiq/EnforceDatabaseHealthSignalDeferral -- Worker only writes to Redis
    include Gitlab::EventStore::Subscriber

    CACHE_RESET_BATCH_SIZE = 1000

    data_consistency :delayed
    feature_category :mcp_server
    urgency :low
    deduplicate :until_executed, if_deduplicated: :reschedule_once
    idempotent!

    def handle_event(event)
      case event
      when ::ProjectAuthorizations::AuthorizationsAddedEvent, ::ProjectAuthorizations::AuthorizationsRemovedEvent
        clear_member_cache(event.event_data[:user_ids])
      when ::Members::AddedCloudEvent
        clear_member_cache(event.event_data[:invited_user_ids])
      when ::Members::AcceptedInviteCloudEvent, ::Members::DestroyedCloudEvent
        clear_member_cache(Array.wrap(event.event_data[:user_id]))
      end
    end

    private

    def clear_member_cache(user_ids)
      ids = user_ids.compact.uniq
      return if ids.empty?

      ids.each_slice(CACHE_RESET_BATCH_SIZE) do |batch|
        ::Ai::UserAuthorizer.clear_group_with_mcp_server_enabled_cache(batch)
      end
    end
  end
end
