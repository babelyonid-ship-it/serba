# frozen_string_literal: true

module Mutations
  module Ai
    module ProjectMemories
      # The project argument and the session scope both project memory mutations need.
      module WritesProjectMemory
        extend ActiveSupport::Concern

        included do
          include ::Mutations::FindsProject

          argument :project_path, GraphQL::Types::ID,
            required: true,
            description: 'Full path of the project the entry belongs to.'
        end

        class_methods do
          # @note Remote flow runs call these mutations with their session token.
          def authorization_scopes
            super + [:ai_workflows]
          end
        end

        private

        # @note A top-level error, because MCP turns this type into a retry hint that `errors` cannot carry.
        def raise_rate_limited!(response)
          return unless response.reason == :rate_limited

          raise ::Gitlab::Graphql::Errors::RateLimitedError.new(
            response.message, limit: ::Ai::ProjectMemories::BaseService::WRITE_RATE_LIMIT
          )
        end
      end
    end
  end
end
