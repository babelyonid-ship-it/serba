# frozen_string_literal: true

module ComplianceManagement
  module MergeRequests
    # No-op: legacy merge request compliance violations are no longer recorded.
    # The class stays until the job removal migration ships, so queued jobs drain harmlessly.
    # @todo Remove with a `sidekiq_remove_jobs` migration in 19.8+: https://gitlab.com/gitlab-org/gitlab/-/work_items/646057
    class ComplianceViolationsConsistencyWorker
      include ApplicationWorker
      # This worker does not perform work scoped to a context
      include CronjobQueue # rubocop:disable Scalability/CronWorkerContext

      idempotent!
      data_consistency :always
      feature_category :compliance_management
      urgency :low

      def perform; end
    end
  end
end
