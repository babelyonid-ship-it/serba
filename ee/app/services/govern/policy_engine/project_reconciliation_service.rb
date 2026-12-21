# frozen_string_literal: true

module Govern
  module PolicyEngine
    # Evaluates one project against the policies of a lifecycle trigger, such as
    # project.after_create. A temporary error is raised, so the caller can retry.
    class ProjectReconciliationService
      include EvaluationErrorHandling
      include Gitlab::Loggable
      include Gitlab::Utils::StrongMemoize

      EVENT_NAME = 'govern_reconciliation_evaluation'

      def initialize(project:, trigger:)
        @project = project
        @trigger = trigger
      end

      def execute
        evaluated = false

        if applicable?
          handle_evaluation_failures(trigger: trigger, subject_id: project.id) do
            log_evaluation(evaluate)
            evaluated = true
          end
        end

        ServiceResponse.success(payload: { evaluated: evaluated })
      end

      private

      attr_reader :project, :trigger

      delegate :organization, to: :project

      def applicable?
        experiment_active? && policy_set.present? && policy_set.applies_to?(project: project, trigger: trigger)
      end

      # @note Skips the policy store read unless the organization or the top-level
      #   group has opted in.
      def experiment_active?
        organization.policy_store_experiment_active? || project.policy_store_experiment_active?
      end

      # @note The set leaves out a policy whose organization or top-level group has
      #   not opted in, so a project without an opted-in policy skips the engine.
      #   It is nil when the policies cannot be read and a retry would not help.
      def policy_set
        handle_policy_read_failures(trigger: trigger, subject_id: project.id) do
          BatchPolicySet.new(organization: organization, projects: [project]).load_policies(trigger)
        end.presence
      end
      strong_memoize_attr :policy_set

      def evaluate
        evaluate_with_engine!(
          subject: project, actor: EvaluationActor.for(organization.id), trigger: trigger, policy_set: policy_set
        )
      end

      def log_evaluation(result)
        Gitlab::AppJsonLogger.info(build_structured_payload_labkit(
          event: EVENT_NAME,
          feature_category: :security_policy_management,
          trigger: trigger,
          Labkit::Fields::GL_PROJECT_ID => project.id,
          verdict: result.verdict,
          decisions_count: result.decisions.size
        ))
      end
    end
  end
end
