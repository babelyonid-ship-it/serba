# frozen_string_literal: true

module Security
  module ScanResultPolicies
    # Evaluates license_scanning approval policy rules for a pipeline's merge requests.
    # Separate from Ci::SyncReportsToReportApprovalRulesWorker so that worker's volume
    # doesn't hold these evaluations past the policy evaluation timeout.
    class SyncLicenseScanningRulesWorker
      include ApplicationWorker

      # Reads reports and approval rules written just before the enqueue; a lagging replica could
      # miss a child pipeline's SBOM and pass a rule the full report fails.
      data_consistency :always # rubocop:disable SidekiqLoadBalancing/WorkerDataConsistency -- see above
      idempotent!
      deduplicate :until_executed, if_deduplicated: :reschedule_once
      sidekiq_options retry: 3
      urgency :low

      feature_category :security_policy_management

      # Deferring on the WAL archive queue can push the job past the policy evaluation timeout.
      defer_on_database_health_signal :gitlab_main, [:approval_merge_request_rules], 1.minute,
        indicators: ::Gitlab::Database::HealthStatus::DEFAULT_INDICATORS -
          [::Gitlab::Database::HealthStatus::Indicators::WriteAheadLog]

      def self.enabled_for?(project)
        Feature.enabled?(:license_scanning_rules_dedicated_worker, project)
      end

      def self.perform_async_for(pipeline)
        project = pipeline.project
        return unless enabled_for?(project)
        return unless cached_license_rules?(project)

        perform_async(pipeline.id)
      end

      # @note Fork network members always run, as their merge requests can target another project.
      def self.license_rules?(project)
        project.fork_network_member.present? ||
          project.approval_policy_rules.undeleted.type_license_finding.exists?
      end

      # @note Memoized per request or job, so a job looping over a project's pipelines checks once.
      #   Not for policy link jobs: a later link in the same job would read a stale `false`.
      def self.cached_license_rules?(project)
        ::Gitlab::SafeRequestStore.fetch("license_scanning_rules_gate:#{project.id}") do
          license_rules?(project)
        end
      end

      def perform(pipeline_id)
        pipeline = ::Ci::Pipeline.find_by_id(pipeline_id)
        return unless pipeline

        ::Security::SyncLicenseScanningRulesService.execute(pipeline)
      end
    end
  end
end
