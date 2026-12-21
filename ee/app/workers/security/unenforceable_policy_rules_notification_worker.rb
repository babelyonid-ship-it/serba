# frozen_string_literal: true

module Security
  class UnenforceablePolicyRulesNotificationWorker
    include ApplicationWorker

    idempotent!
    deduplicate :until_executed, if_deduplicated: :reschedule_once
    data_consistency :sticky
    concurrency_limit -> { WorkerAttributes.env_concurrency_limit(self, 200) }
    concurrency_limit_scope :root_namespace, max_percentage: 0.5,
      enabled: -> {
        Feature.enabled?(:unenforceable_policy_rules_notification_worker_concurrency_limit_scope, :instance)
      }
    feature_category :security_policy_management

    def perform(merge_request_id, params = {})
      merge_request = MergeRequest.find_by_id(merge_request_id)

      return unless merge_request

      project = merge_request.project
      return unless ::Security::PolicyAvailability.any_available?(project)

      return if !merge_request_has_approval_policy_rules?(merge_request) &&
        params['force_without_approval_rules'].blank?

      Security::UnenforceablePolicyRulesNotificationService.new(merge_request).execute
    end

    private

    # An approval rule can be linked to its policy by either column - legacy rules carry only
    # scan_result_policy_id. Either link is enough to block the merge request in
    # CheckSecurityPolicyViolationsService, so both have to be evaluated here.
    def merge_request_has_approval_policy_rules?(merge_request)
      merge_request.approval_rules.with_approval_policy_rule.any? ||
        merge_request.approval_rules.with_scan_result_policy_read.any?
    end
  end
end
