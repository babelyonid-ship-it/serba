# frozen_string_literal: true

module Ai
  module DuoWorkflows
    class AgentPresencePresenter < WorkflowPresenter
      def session_id
        workflow.id
      end

      def session_web_path
        url_builder.build(workflow, only_path: true)
      end

      def agent_name
        super if agent_visible?
      end

      def agent_catalog_web_path
        return unless agent_visible?

        item = workflow.ai_catalog_item_version&.item
        return unless item

        url_builder.build(item, only_path: true)
      end

      private

      # @note Follows the visibility of the session's user.
      def agent_visible?
        Ability.allowed?(try(:current_user), :read_user, workflow.user)
      end
    end
  end
end
