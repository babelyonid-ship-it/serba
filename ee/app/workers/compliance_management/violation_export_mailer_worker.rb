# frozen_string_literal: true

module ComplianceManagement
  # No-op: the legacy merge request violations CSV export was removed.
  # The class stays until the job removal migration ships, so queued jobs drain harmlessly.
  # @todo Remove with a `sidekiq_remove_jobs` migration in 19.8+: https://gitlab.com/gitlab-org/gitlab/-/work_items/646057
  class ViolationExportMailerWorker
    include ApplicationWorker

    version 1
    feature_category :compliance_management
    deduplicate :until_executed, including_scheduled: true
    data_consistency :delayed
    urgency :low
    idempotent!

    def perform(user_id, namespace_id, filters = {}, sort = 'SEVERITY_LEVEL_DESC'); end
  end
end
