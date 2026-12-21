# frozen_string_literal: true

module MergeRequests
  class FinalRiskAssessment < ApplicationRecord
    include PartitionedTable
    include ShaAttribute
    include RiskAssessmentPayloads

    self.table_name = 'p_merge_requests_final_risk_assessments'
    self.primary_key = :merge_request_id

    query_constraints :merge_request_id, :merged_at

    sha_attribute :head_sha
    sha_attribute :patch_id_sha
    sha_attribute :criteria_digest

    belongs_to :merge_request, optional: false
    belongs_to :duo_workflow, class_name: 'Ai::DuoWorkflows::Workflow', optional: true

    enum :risk_level, MergeRequests::RiskLevel.values, prefix: true

    partitioned_by :merged_at, strategy: :monthly, retain_for: :ever

    populate_sharding_key :project_id, source: :merge_request

    validates :project_id, :merged_at, :assessed_at, :criteria, :results, :schema_version,
      presence: true
    validates :head_sha, :patch_id_sha, :criteria_digest,
      presence: true,
      length: { maximum: 64 }
    validates :changed_files_count, :assessed_files_count,
      numericality: { only_integer: true, greater_than_or_equal_to: 0 }
    validates :assessed_files_count,
      numericality: { less_than_or_equal_to: :changed_files_count },
      if: :changed_files_count
  end
end
