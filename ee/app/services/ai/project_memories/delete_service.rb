# frozen_string_literal: true

module Ai
  module ProjectMemories
    class DeleteService < BaseService
      def execute
        error = authorization_error
        return error if error

        return error(s_('AiProjectMemory|Provide one memory ID.'), :invalid) unless params[:id].is_a?(String)

        unless session.interactive?
          return error(s_('AiProjectMemory|Only interactive sessions can delete project memory.'), :forbidden)
        end

        error = write_error
        return error if error

        deleted = authored_memories.with_opaque_ids(params[:id]).delete_all
        return error(s_('AiProjectMemory|Memory not found.'), :not_found) if deleted == 0

        ServiceResponse.success
      end

      private

      def required_permission
        :delete_ai_project_memory
      end
    end
  end
end
