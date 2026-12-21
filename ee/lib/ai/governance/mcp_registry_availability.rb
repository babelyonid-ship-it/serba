# frozen_string_literal: true

module Ai
  module Governance
    # "Available" matches the catalog policies.
    class McpRegistryAvailability
      include Gitlab::Utils::StrongMemoize

      NOT_RELEASED = 'not_released'
      FLAG_DISABLED = 'flag_disabled'
      DUO_UNAVAILABLE = 'duo_unavailable'
      EXPERIMENTS_DISABLED_GROUP = 'experiments_disabled_group'
      EXPERIMENTS_DISABLED_INSTANCE = 'experiments_disabled_instance'

      def initialize(user)
        @user = user
      end

      def unavailable_reason
        ::Ai::Catalog.mcp_servers_available?(user) ? nil : diagnose
      end
      strong_memoize_attr :unavailable_reason

      private

      attr_reader :user

      def diagnose
        unless ::Feature.enabled?(:ai_catalog_mcp_servers, user)
          return NOT_RELEASED if saas? || dedicated?

          return FLAG_DISABLED
        end

        return DUO_UNAVAILABLE unless ::Ai::Catalog.available_for_user?(user)

        unless ::Ai::Catalog.user_can_access_experimental_and_beta_features?(user)
          return saas? ? EXPERIMENTS_DISABLED_GROUP : EXPERIMENTS_DISABLED_INSTANCE
        end

        NOT_RELEASED
      end

      def dedicated?
        ::Gitlab::Dedicated.feature_available?(:ai_catalog_mcp_servers_not_released)
      end

      def saas?
        ::Gitlab::Saas.feature_available?(:ai_catalog)
      end
    end
  end
end
