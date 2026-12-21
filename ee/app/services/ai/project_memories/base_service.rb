# frozen_string_literal: true

module Ai
  module ProjectMemories
    # Shared by every project memory entry point (MCP, REST, GraphQL), so the rules hold for all of them.
    class BaseService < ::BaseProjectService
      MAX_IDS = 50
      WRITE_RATE_LIMIT = :ai_project_memory_write

      # @note The access token, not the caller, decides the session rules.
      def initialize(project:, current_user:, access_token: nil, params: {})
        super(project: project, current_user: current_user, params: params)

        @access_token = access_token
      end

      private

      attr_reader :access_token

      def required_permission
        raise ::Gitlab::AbstractMethodError
      end

      def authorization_error
        unless author && Ability.allowed?(current_user, required_permission, project)
          return error(s_('AiProjectMemory|You do not have access to project memory in this project.'), :forbidden)
        end

        return if session.allows?(project)

        error(s_('AiProjectMemory|This session cannot access project memory in this project.'), :forbidden)
      end

      def write_error
        return unless ::Gitlab::ApplicationRateLimiter.throttled?(
          WRITE_RATE_LIMIT, scope: { user: author, project: project }
        )

        error(::Gitlab::ApplicationRateLimiter.throttled_error_message, :rate_limited)
      end

      # @note Every row belongs to a human. API requests with a composite identity already arrive as the
      #   scoped user; other callers may pass the service account, which resolves to the user it acts for.
      def author
        return unless current_user.is_a?(::User)

        user = current_user
        if user.composite_ai_service_account?
          identity = ::Gitlab::Auth::Identity.fabricate(user)
          user = identity.linked? ? identity.scoped_user : nil
        end

        user if user&.human?
      end
      strong_memoize_attr :author

      def session
        ::Ai::ProjectMemories::Session.new(access_token: access_token, user: current_user)
      end
      strong_memoize_attr :session

      def authored_memories
        ::Ai::ProjectMemory.for_user_and_project(author, project).without_future_partitions
      end

      def too_many_ids_error(ids)
        return if ids.size <= MAX_IDS

        error(format(s_('AiProjectMemory|Provide at most %{count} memory IDs.'), count: MAX_IDS), :invalid)
      end

      def error(message, reason)
        ServiceResponse.error(message: message, reason: reason)
      end
    end
  end
end
