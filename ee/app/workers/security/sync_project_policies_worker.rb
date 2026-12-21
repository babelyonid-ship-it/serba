# frozen_string_literal: true

module Security
  class SyncProjectPoliciesWorker
    include ApplicationWorker
    prepend ::Geo::SkipSecondary

    data_consistency :sticky

    # No including_scheduled: a duplicate from perform_in would be dropped instead of rescheduled
    deduplicate :until_executed, if_deduplicated: :reschedule_once
    idempotent!
    feature_category :security_policy_management

    concurrency_limit -> { WorkerAttributes.env_concurrency_limit(self, 200) }
    concurrency_limit_scope :root_namespace, max_percentage: 0.5,
      enabled: -> {
        Feature.enabled?(:sync_project_policies_worker_concurrency_limit_scope, :instance)
      }

    def perform(project_id, policy_configuration_id, params = {})
      project = Project.find_by_id(project_id)
      policy_configuration = Security::OrchestrationPolicyConfiguration.find_by_id(policy_configuration_id)

      return unless project && policy_configuration

      sync_reason = Security::SecurityOrchestrationPolicies::SyncReason.from_params(params)

      if sync_reason == :configuration_assigned
        Security::SecurityOrchestrationPolicies::LinkPolicyConfigurationService.new(
          project: project,
          configuration: policy_configuration
        ).execute
      elsif sync_reason == :force_resync
        Security::SecurityOrchestrationPolicies::ResyncProjectPoliciesService.new(
          project: project,
          configuration: policy_configuration
        ).execute
      else
        policy_configuration.security_policies.undeleted.pluck_primary_key.each do |security_policy_id|
          Security::SyncProjectPolicyWorker.perform_async(project.id, security_policy_id, {}, {})
        end
      end
    end
  end
end
