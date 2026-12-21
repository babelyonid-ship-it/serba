# frozen_string_literal: true

module Gitlab
  module EventStore
    module Subscriptions
      class McpServerSubscriptions < BaseSubscriptions
        def register
          store.subscribe ::Mcp::NamespaceAccessCacheResetWorker, to: ::Mcp::ServerSettingsChangedEvent

          membership_cache_reset_enabled = ->(_) do
            ::Gitlab::Saas.feature_available?(:mcp_server_saas_only) &&
              ::Feature.enabled?(:mcp_clear_cache_on_membership_events, :instance)
          end
          store.subscribe ::Mcp::MembershipEventCacheResetWorker,
            to: [
              ::ProjectAuthorizations::AuthorizationsAddedEvent,
              ::ProjectAuthorizations::AuthorizationsRemovedEvent,
              ::Members::AddedCloudEvent,
              ::Members::AcceptedInviteCloudEvent,
              ::Members::DestroyedCloudEvent
            ], if: membership_cache_reset_enabled
        end
      end
    end
  end
end
