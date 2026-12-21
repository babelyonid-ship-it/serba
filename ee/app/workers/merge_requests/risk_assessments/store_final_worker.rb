# frozen_string_literal: true

module MergeRequests
  module RiskAssessments
    class StoreFinalWorker
      include Gitlab::EventStore::Subscriber

      feature_category :dap_code_review
      data_consistency :sticky
      urgency :low
      idempotent!

      defer_on_database_health_signal :gitlab_main_org, [:p_merge_requests_final_risk_assessments], 1.minute

      # @note Runs on every merge. Most merge requests have no risk assessment, so this is checked first
      #   with one query, before the lookups that the feature flag needs.
      def self.dispatch?(event)
        merge_request_id = event.data[:merge_request_id]
        return false unless RiskAssessment.for_merge_request(merge_request_id).exists?

        merge_request = MergeRequest.find_by_id(merge_request_id)
        return false unless merge_request

        Feature.enabled?(:duo_mr_risk_assessment, merge_request.project.root_ancestor)
      end

      def handle_event(event)
        merge_request = MergeRequest.find_by_id(event.data[:merge_request_id])
        return unless merge_request

        response = StoreFinalService.new(merge_request).execute

        log_extra_metadata_on_done(:merge_request_id, merge_request.id)
        log_extra_metadata_on_done(:status, response.status.to_s)
        log_extra_metadata_on_done(:message, response.message)
      end
    end
  end
end
