# frozen_string_literal: true

# Worker for syncing report_type approval_rules approvals_required
module Ci
  class SyncReportsToReportApprovalRulesWorker
    include ApplicationWorker

    data_consistency :always
    idempotent!
    deduplicate :until_executed, if_deduplicated: :reschedule_once

    sidekiq_options retry: 3
    include PipelineBackgroundQueue

    feature_category :repository_services

    urgency :low
    worker_resource_boundary :unknown
    defer_on_database_health_signal :gitlab_main, [:approval_merge_request_rules], 1.minute

    # @note Deferring on the WAL archive queue can push the job past the 150 seconds
    #   policy evaluation timeout.
    def self.database_health_check_attrs
      attrs = super
      return attrs unless Feature.enabled?(:approval_rules_sync_ignores_wal_archive_queue, :instance)

      attrs.merge(
        indicators: ::Gitlab::Database::HealthStatus::DEFAULT_INDICATORS -
          [::Gitlab::Database::HealthStatus::Indicators::WriteAheadLog])
    end

    def self.perform_async_for(pipeline)
      return if skip_without_approval_rules?(pipeline.project)

      perform_async(pipeline.id)
      ::Security::ScanResultPolicies::SyncLicenseScanningRulesWorker.perform_async_for(pipeline)
    rescue ActiveRecord::ActiveRecordError => e
      # Callers enqueue other jobs after this one, so a failed read must not skip them.
      Gitlab::ErrorTracking.track_exception(e, Labkit::Fields::GL_PIPELINE_ID => pipeline.id)
      perform_async(pipeline.id)
    end

    # @note Outside a fork network, the MRs a pipeline touches target its own project, so rules
    #   carry its project_id. Fork networks always run, as MRs can target another project.
    def self.skip_without_approval_rules?(project)
      return false if project.fork_network_member

      !ApprovalMergeRequestRule.for_project(project.id).exists?
    end

    def perform(pipeline_id)
      pipeline = Ci::Pipeline.find_by_id(pipeline_id)
      return unless pipeline
      # Checked again, as rules can be removed while the job waits.
      return if self.class.skip_without_approval_rules?(pipeline.project)

      ::Ci::SyncReportsToApprovalRulesService.new(pipeline).execute

      ::Ci::UpdateApprovalRulesForRelatedMrsWorker.perform_async(pipeline.id)
    end
  end
end
