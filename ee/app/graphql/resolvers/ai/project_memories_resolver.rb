# frozen_string_literal: true

module Resolvers
  module Ai
    class ProjectMemoriesResolver < BaseResolver
      feature_category :duo_agent_platform

      type ::Types::Ai::ProjectMemoryType.connection_type, null: true

      # @note Access, session rules, and the beta gate live in the services, shared with the other entry points.
      authorize_granular_token permissions: :read_ai_project_memory, boundary: :itself, boundary_type: :project

      MAX_IDS = ::Ai::ProjectMemories::BaseService::MAX_IDS

      argument :ids, [GraphQL::Types::String],
        required: false,
        validates: { length: { minimum: 1, maximum: MAX_IDS }, allow_null: true },
        description: 'Opaque IDs of the entries to return. ' \
          'Returns every entry of the current user when omitted. ' \
          "At most #{MAX_IDS} IDs."

      def resolve(ids: nil)
        service = ids ? ::Ai::ProjectMemories::GetService : ::Ai::ProjectMemories::ListService
        response = service.new(
          project: object,
          current_user: current_user,
          access_token: context[:access_token],
          params: { ids: ids }
        ).execute

        return response.payload[:memories] if response.success?

        raise_resource_not_available_error!(response.message)
      end
    end
  end
end
