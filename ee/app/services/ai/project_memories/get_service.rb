# frozen_string_literal: true

module Ai
  module ProjectMemories
    class GetService < BaseService
      def execute
        error = authorization_error
        return error if error

        ids = Array(params[:ids]).uniq
        return error(s_('AiProjectMemory|Provide at least one memory ID.'), :invalid) if ids.empty?

        error = too_many_ids_error(ids)
        return error if error

        memories = authored_memories.preload_project.with_opaque_ids(ids).order_by_created_at_desc.to_a
        return error(s_('AiProjectMemory|Memory not found.'), :not_found) if memories.empty?

        ServiceResponse.success(payload: { memories: memories })
      end

      private

      def required_permission
        :read_ai_project_memory
      end
    end
  end
end
