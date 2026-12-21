# frozen_string_literal: true

module Vulnerabilities
  class Flag < ::SecApplicationRecord
    self.table_name = 'vulnerability_flags'

    belongs_to :finding, class_name: 'Vulnerabilities::Finding', foreign_key: 'vulnerability_occurrence_id', inverse_of: :vulnerability_flags, optional: false
    FALSE_POSITIVE_DETECTION_STATUSES = {
      not_started: 0,
      dismissed: 1,
      detected_as_fp: 2,
      detected_as_not_fp: 3,
      failed: 4
    }.freeze

    DISMISSABLE_STATUSES = %i[detected_as_fp detected_as_not_fp].freeze

    WORKFLOW_TRIGGER_STATUSES = %i[failed detected_as_not_fp].freeze

    AI_SAST_FP_DETECTION_ORIGIN = 'ai_sast_fp_detection'
    AI_SECRET_DETECTION_FP_DETECTION_ORIGIN = 'ai_secret_detection_fp_detection'

    AI_MANAGED_ORIGINS = [
      AI_SAST_FP_DETECTION_ORIGIN,
      AI_SECRET_DETECTION_FP_DETECTION_ORIGIN
    ].freeze

    MAX_FLAGS_PER_FINDING = 10

    belongs_to :workflow, class_name: '::Ai::DuoWorkflows::Workflow', optional: true

    # True when a flow wrote this flag but its workflow could not be authorized; starting
    # resolution unchained would reset the chain.
    attr_accessor :parent_workflow_unresolved

    validates :origin, length: { maximum: 255 }
    validates :description, length: { maximum: 100000 }
    validates :flag_type, presence: true, uniqueness: { scope: [:vulnerability_occurrence_id, :origin] }
    validates :confidence_score, inclusion: { in: 0.0..1.0 }
    validate :finding_below_flag_limit, if: :entering_flag_limit?

    enum :flag_type, {
      false_positive: 0
    }

    enum :status, FALSE_POSITIVE_DETECTION_STATUSES
    scope :by_finding_id, ->(finding_ids) { where(finding: finding_ids) }
    scope :latest, -> { order(updated_at: :desc) }
    scope :counted_toward_flag_limit, -> { where.not(origin: AI_MANAGED_ORIGINS).where.not(status: :dismissed) }

    after_commit :trigger_resolution_workflow, on: [:create, :update], if: :should_trigger_resolution_workflow?

    scope :with_associations, -> do
      includes(
        finding: [
          :project,
          { vulnerability: [:group, :author, :project] }
        ]
      )
    end

    scope :with_status, ->(status) { where(status: statuses[status]) }
    # The current flag is the one updated last, as in `latest`: detection updates its flag in place,
    # so it can be newer than a removal with a higher id.
    scope :last_false_positive_per_finding, -> {
      where(<<~SQL.squish)
        vulnerability_flags.id = (
          SELECT lpf.id
          FROM vulnerability_flags AS lpf
          WHERE lpf.vulnerability_occurrence_id = vulnerability_flags.vulnerability_occurrence_id
          AND lpf.flag_type = #{flag_types[:false_positive]}
          ORDER BY lpf.updated_at DESC, lpf.id DESC
          LIMIT 1
        )
      SQL
    }

    def self.pluck_with_limit(size, *columns)
      limit(size).pluck(*columns)
    end

    def initialize(attributes)
      attributes = attributes.to_h if attributes.respond_to?(:to_h)
      super
    end

    def dismissable?
      status.to_sym.in?(DISMISSABLE_STATUSES)
    end

    def triggers_resolution_workflow?
      required_confidence = ::Vulnerabilities::AiTriage::Eligibility
        .configuration_for(finding.project, :sast_vulnerability_resolution)[:false_positive_confidence]

      return status.to_sym.in?(WORKFLOW_TRIGGER_STATUSES) if required_confidence.blank?
      return detected_as_fp? if required_confidence == 'likely_false_positive'

      detected_as_not_fp?
    end

    def eligible_for_resolution_workflow?(caller_context = resolution_workflow_caller_context)
      return false unless origin == AI_SAST_FP_DETECTION_ORIGIN
      return false unless triggers_resolution_workflow?
      return false unless finding.resolution_workflow_enabled?
      return false unless finding.eligible_for_resolution_workflow?
      return false unless resolvable_ref?

      duo_workflow_user_available?(caller_context)
    end

    # Nil unless a flow wrote this flag with chaining enabled. Only read for the save that wrote it:
    # the worker takes the parent from its arguments, as a later write can change this row.
    def resolution_workflow_caller_context
      return unless workflow
      # A chain needs a human root, so a flag from an automatic run starts an automatic resolution instead.
      return if ::Ai::DuoWorkflows::Workflow::AUTONOMOUS_TRIGGER_SOURCES.include?(workflow.trigger_source)
      return unless Feature.enabled?(:ai_flow_trigger_chaining, finding.project.root_ancestor)

      ::Ai::FlowTriggers::CallerContext.new(parent_workflow: workflow)
    end

    private

    # @note AI flags are bounded by their fixed origins, and dismissed flags are created by the dismiss action.
    #   Undismissing a flag through an update adds it to the count, so it's checked like a new flag.
    def entering_flag_limit?
      return false if AI_MANAGED_ORIGINS.include?(origin) || dismissed?

      new_record? || status_changed?(from: 'dismissed')
    end

    def finding_below_flag_limit
      return unless vulnerability_occurrence_id

      flags = self.class.by_finding_id(vulnerability_occurrence_id).counted_toward_flag_limit
      return if flags.limit(MAX_FLAGS_PER_FINDING).count < MAX_FLAGS_PER_FINDING

      errors.add(:base, :flag_limit_reached,
        message: format(n_('Finding has reached the limit of %{count} flag',
          'Finding has reached the limit of %{count} flags', MAX_FLAGS_PER_FINDING), count: MAX_FLAGS_PER_FINDING))
    end

    # @note Merge request finding vulnerabilities have no context and aren't on the default branch. Untracking a ref
    #   destroys its context and leaves the ID dangling, so those findings are skipped, not resolved on the default branch.
    def resolvable_ref?
      return false unless finding.vulnerability&.present_on_default_branch?

      context = finding.project_tracked_context
      return finding.security_project_tracked_context_id.nil? if context.nil?
      return true if context.is_default?

      context.tracked? &&
        ::Security::VAC.enabled?(finding.project) &&
        Feature.enabled?(:auto_sast_vr_non_default_branches, finding.project)
    end

    def auto_run_resolution_workflow?
      ::Vulnerabilities::AiTriage::Eligibility.auto_run?(finding.vulnerability, :sast_vulnerability_resolution)
    end

    def trigger_resolution_workflow
      caller_context = resolution_workflow_caller_context

      if caller_context
        ::Vulnerabilities::TriggerResolutionWorkflowWorker.perform_async(id, nil, caller_context.parent_workflow.id)
      else
        ::Vulnerabilities::TriggerResolutionWorkflowWorker.perform_async(id)
      end
    end

    def should_trigger_resolution_workflow?
      return false unless saved_change_to_id? || saved_change_to_status?
      return false if parent_workflow_unresolved
      return false unless eligible_for_resolution_workflow?
      return false unless auto_run_resolution_workflow?

      # Automatic SAST false positive detection runs for newly created eligible vulnerabilities.
      # Automatic resolution can be incorrectly skipped only if all of these happen:
      # - The automatic detection workflow is still running.
      # - The same finding is added to a bulk detection execution.
      # - The automatic result arrives after the bulk execution starts.
      # We currently accept this rare race since resolution can still be triggered manually,
      # and avoiding it would require a larger redesign.
      !part_of_bulk_sast_fp_execution?
    end

    def duo_workflow_user_available?(caller_context)
      user = caller_context ? caller_context.root_human : finding.vulnerability.author
      return false unless user

      Ability.allowed?(user, :duo_workflow, finding.project)
    end

    def part_of_bulk_sast_fp_execution?
      execution = ::Vulnerabilities::BulkDuoWorkflow::ExecutionState.latest(
        project_id: finding.project_id,
        workflow: ::Vulnerabilities::TriggerFalsePositiveDetectionWorkflowWorker::WORKFLOW_DEFINITION
      )

      return false unless execution

      execution.contains_item?(finding.uuid)
    end
  end
end
