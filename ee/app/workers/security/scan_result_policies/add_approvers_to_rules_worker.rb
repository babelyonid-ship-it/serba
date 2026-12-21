# frozen_string_literal: true

module Security
  module ScanResultPolicies
    class AddApproversToRulesWorker
      include Gitlab::EventStore::Subscriber

      data_consistency :sticky
      feature_category :security_policy_management
      idempotent!

      concurrency_limit -> { WorkerAttributes.env_concurrency_limit(self, 200) }

      class << self
        def projects(event)
          project_ids = Array.wrap(event.data[:project_id] || event.data[:project_ids])

          Project.id_in(project_ids).with_scan_result_policy_reads
        end

        def dispatch?(event)
          projects(event).any? { |project| process_project?(project) }

          # TODO: Add check if we have any rules in defined policies that requires this worker to perform
          # TODO: This will be possible after delivery of https://gitlab.com/groups/gitlab-org/-/epics/9971
        end

        def process_project?(project)
          project.has_approval_policy_rules? &&
            ::Security::PolicyAvailability.available?(project, :security_orchestration_policies)
        end
      end

      def handle_event(event)
        user_ids = event.data[:user_ids]
        return if user_ids.blank?

        projects = self.class.projects(event)
          .with_namespace.with_group.with_compliance_framework_settings
          .find_each.select { |project| self.class.process_project?(project) }
        return if projects.empty?

        batch = Security::ScanResultPolicies::AddApproversBatch.new(projects, user_ids) if batch_lookups?
        configurations_by_id = {}

        projects.each do |project|
          Security::ScanResultPolicies::AddApproversToRulesService
            .new(project: project, configurations_by_id: configurations_by_id, batch: batch)
            .execute(user_ids)
        end
      end

      private

      def batch_lookups?
        Feature.enabled?(:add_approvers_batch_lookups, :instance)
      end
    end
  end
end
