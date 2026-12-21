# frozen_string_literal: true

module ComplianceManagement
  module MergeRequests
    # No-op: legacy merge request compliance violations are no longer recorded.
    # The class stays until the job removal migration ships, so queued jobs drain harmlessly.
    # @todo Remove with a `sidekiq_remove_jobs` migration in 19.8+: https://gitlab.com/gitlab-org/gitlab/-/work_items/646057
    class ComplianceViolationsWorker
      include ApplicationWorker

      data_consistency :always

      sidekiq_options retry: 3
      idempotent!

      feature_category :compliance_management

      def perform(merge_request_id); end
    end
  end
end
