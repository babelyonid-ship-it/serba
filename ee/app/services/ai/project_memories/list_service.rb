# frozen_string_literal: true

module Ai
  module ProjectMemories
    class ListService < BaseService
      # @note The relation is not paginated, so cursor pagination works. Callers must paginate it.
      def execute
        error = authorization_error
        return error if error

        ServiceResponse.success(payload: { memories: authored_memories.preload_project.order_by_created_at_desc })
      end

      private

      def required_permission
        :read_ai_project_memory
      end
    end
  end
end
