# frozen_string_literal: true

module Ai
  module ProjectMemories
    # Rows are immutable, so an edit is a save that replaces rows. A replaced row that is
    # already gone means another session changed it first.
    class SaveService < BaseService
      ConflictError = Class.new(StandardError)

      LIMIT_NAME = :ai_project_memories_per_user

      def execute
        error = authorization_error || too_many_ids_error(replaces) || session_error ||
          delete_permission_error || write_error
        return error if error

        memory = save_memory
        return error(memory.errors.full_messages.to_sentence, :invalid) unless memory.persisted?

        ServiceResponse.success(payload: { memory: memory })
      rescue ConflictError
        error(s_('AiProjectMemory|A memory to replace no longer exists. List memories and try again.'), :conflict)
      end

      private

      def required_permission
        :create_ai_project_memory
      end

      def session_error
        return if session.interactive?

        if replaces.any?
          return error(s_('AiProjectMemory|Only interactive sessions can replace project memory.'), :forbidden)
        end

        return unless at_cap?

        error(
          s_('AiProjectMemory|Project memory is full. Consolidate or delete entries in an interactive session.'),
          :memory_full
        )
      end

      # @note A replace deletes the rows it names, and a save at the cap trims the oldest, so the
      #   caller needs the delete permission before either one, as a user and as a token.
      def delete_permission_error
        return unless replaces.any? || at_cap?

        unless Ability.allowed?(current_user, :delete_ai_project_memory, project)
          return error(s_('AiProjectMemory|You do not have access to project memory in this project.'), :forbidden)
        end

        response = ::Authz::Tokens::AuthorizeGranularScopesService.new(
          boundaries: [::Authz::Boundary.for(project)],
          permissions: [:delete_ai_project_memory],
          token: access_token
        ).execute

        error(response.message, :forbidden) unless response.success?
      end

      # @note Memoized, so a trim runs only where the delete gate above passed, either
      #   through `replaces` or through this same value.
      def at_cap?
        project.actual_limits.exceeded?(LIMIT_NAME, authored_memories)
      end
      strong_memoize_attr :at_cap?

      def save_memory
        memory = nil

        ::Ai::ProjectMemory.transaction do
          replaced = replace_memories

          memory = authored_memories.create(
            summary: params[:summary],
            content: params[:content],
            confidential: replaced.any?(&:confidential),
            source_workflow: session.workflow
          )
          raise ActiveRecord::Rollback unless memory.persisted?

          trim_to_cap if session.interactive? && at_cap?
        end

        memory
      end

      # @note Interactive saves only: autonomous sessions never delete rows.
      def trim_to_cap
        limit = project.actual_limits.limit_for(LIMIT_NAME)
        authored_memories.beyond_newest(limit).delete_all if limit
      end

      def replace_memories
        return [] if replaces.empty?

        replaced = authored_memories.lock_opaque_ids(replaces)
        raise ConflictError unless replaced.size == replaces.size

        authored_memories.with_opaque_ids(replaces).delete_all

        replaced
      end

      def replaces
        Array(params[:replaces]).uniq
      end
      strong_memoize_attr :replaces
    end
  end
end
