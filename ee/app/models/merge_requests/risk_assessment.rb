# frozen_string_literal: true

module MergeRequests
  class RiskAssessment < ApplicationRecord
    include PartitionedTable
    include ShaAttribute
    include RiskAssessmentPayloads

    RETENTION_PERIOD = 6.months

    self.table_name = 'p_merge_requests_risk_assessments'
    self.primary_key = :id

    query_constraints :id, :partition_month

    attribute :partition_month, :date, default: -> { Time.current.utc.to_date.beginning_of_month }

    sha_attribute :head_sha
    sha_attribute :patch_id_sha
    sha_attribute :criteria_digest

    belongs_to :merge_request, optional: false
    belongs_to :duo_workflow, class_name: 'Ai::DuoWorkflows::Workflow', optional: true

    enum :risk_level, MergeRequests::RiskLevel.values, prefix: true
    enum :failure_reason, MergeRequests::RiskAssessmentFailureReason.values, prefix: true

    partitioned_by :partition_month, strategy: :monthly, retain_for: RETENTION_PERIOD

    populate_sharding_key :project_id, source: :merge_request

    state_machine :status, initial: :running do
      MergeRequests::RiskAssessmentStatus.definition.each do |name, content|
        state name, value: content[:value]
      end
    end

    validates :project_id, :partition_month, :criteria, :schema_version,
      presence: true
    validates :head_sha, :criteria_digest,
      presence: true,
      length: { maximum: 64 }
    validates :patch_id_sha,
      length: { maximum: 64 },
      allow_nil: true
    validates :results, :changed_files_count, :assessed_files_count, :completed_at,
      presence: true,
      if: :completed?
    validates :failure_reason,
      presence: true, if: :failed?
    validates :failure_reason,
      absence: true, unless: :failed?
    validates :changed_files_count, :assessed_files_count,
      numericality: { only_integer: true, greater_than_or_equal_to: 0 },
      allow_nil: true
    validates :assessed_files_count,
      numericality: { less_than_or_equal_to: :changed_files_count },
      allow_nil: true,
      if: :changed_files_count

    # Always bounds the partitions, so that a read does not plan every partition.
    scope :for_merge_request, ->(merge_request) do
      where(merge_request: merge_request, partition_month: retained_partition_months)
    end

    def self.latest_completed_for_patch_id(patch_id_sha)
      with_status(:completed).where(patch_id_sha: patch_id_sha).order(completed_at: :desc).first
    end

    def self.retained_partition_months
      RETENTION_PERIOD.ago.utc.to_date.beginning_of_month..Time.current.utc.to_date.beginning_of_month
    end

    # @note The unique index relies on one value per month.
    def partition_month=(value)
      super(value&.to_date&.beginning_of_month)
    end
  end
end
