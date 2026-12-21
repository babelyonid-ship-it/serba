# frozen_string_literal: true

module Ai
  module DuoWorkflows
    module AgentPresence
      def self.session_user_as_author?(root)
        Feature.enabled?(:agent_presence_note_author, root)
      end

      def self.output_author(posting_user, service_account_id:, session_user:, root:)
        return posting_user unless service_account_id && posting_user.id == service_account_id
        return posting_user unless session_user_as_author?(root)

        session_user
      end

      def self.created_session(record)
        case record
        when ::Issue
          WorkflowWorkItem.created_for_work_items_order_by_id_asc([record.id]).first&.workflow
        when ::MergeRequest
          WorkflowMergeRequest.created_for_merge_requests_order_by_id_asc([record.id]).first&.workflow
        end
      end

      def self.created_record_note_author(record, user)
        return unless ::Gitlab::Auth::Identity.resolve_composite_identity_actor(user)&.service_account?

        workflow = created_session(record)
        return unless workflow&.session_service_account?(user)

        workflow.output_author(workflow.service_account)
      end
    end
  end
end
