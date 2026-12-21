# frozen_string_literal: true

module Ai
  module FlowTriggers
    # @note Records the code a trigger-started run was dispatched against.
    #
    # This cannot ride on `duo_session_created`: the workload branch is only cut after the
    # session exists, so the ref is unknown by the time that event is written. The trigger,
    # event and identities are on that event; both events share the workflow as their target.
    class AuditDispatchService
      def initialize(workflow:, project:, branch_payload:)
        @workflow = workflow
        @project = project
        @branch_payload = branch_payload
      end

      def execute
        return unless @workflow.trigger_flow_trigger_id

        ::Gitlab::Audit::Auditor.audit(
          name: 'flow_trigger_dispatched',
          author: @workflow.user,
          scope: @project,
          target: @workflow,
          target_details: "#{@workflow.workflow_definition} session #{@workflow.id}",
          message: 'Dispatched a Duo flow run from a trigger',
          additional_details: details
        )
      rescue StandardError => e
        Gitlab::ErrorTracking.track_exception(e, workflow_id: @workflow.id)
      end

      private

      def details
        {
          ref: @branch_payload[:ref],
          requested_source_branch: @branch_payload[:requested_source_branch],
          source_branch: @branch_payload[:source_branch],
          sha: @branch_payload[:sha],
          fell_back_to_default_branch: @branch_payload[:fell_back_to_default_branch]
        }.compact
      end
    end
  end
end
