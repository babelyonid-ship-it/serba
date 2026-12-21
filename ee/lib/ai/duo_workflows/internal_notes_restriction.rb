# frozen_string_literal: true

module Ai
  module DuoWorkflows
    # Workplan sessions post their output where people without `read_internal_note`
    # can read it, so they must never read internal notes in the first place.
    module InternalNotesRestriction
      module_function

      def workflow_definition?(workflow_definition)
        workflow_definition == workplan_reference
      end

      # @note Reads the session from the token's `duo_workflow:<id>` scope, never from the
      #   client-supplied X-Gitlab-Duo-Workflow-Id header.
      def current_request?
        workflow_id = WorkflowTokenScope.workflow_id_from(::Current.token_info&.dig(:token_scopes))
        return false unless workflow_id

        ::Gitlab::SafeRequestStore.fetch([:ai_internal_notes_restriction, workflow_id]) do
          ::Ai::DuoWorkflows::Workflow
            .id_in(workflow_id)
            .with_workflow_definition(workplan_reference)
            .exists?
        end
      end

      def workplan_reference
        ::Ai::Catalog::FoundationalFlow.workplan_v1.reference
      end
    end
  end
end
