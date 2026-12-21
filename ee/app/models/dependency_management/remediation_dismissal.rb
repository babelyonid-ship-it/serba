# frozen_string_literal: true

module DependencyManagement
  # One version a maintainer closed an auto-remediation merge request for. The remediation row
  # tracks only the latest proposal, so a proposal at another version would otherwise replace the close.
  class RemediationDismissal < ::SecApplicationRecord
    self.table_name = 'dependency_management_remediation_dismissals'

    UNIQUE_INDEX = :idx_dm_remediation_dismissals_on_remediation_and_version

    belongs_to :remediation, class_name: 'DependencyManagement::Remediation', optional: false
    belongs_to :project, optional: false
    belongs_to :merge_request, optional: true

    validates :version, presence: true, length: { maximum: 255 }
    validates :dismissed_at, presence: true

    scope :with_merge_request, -> { preload(merge_request: :target_project) }

    # A nil id would otherwise match every close whose merge request the loose foreign key nullified.
    scope :for_merge_request, ->(merge_request) do
      merge_request.id ? where(merge_request_id: merge_request.id) : none
    end

    # @note A second close at one version keeps the later one.
    def self.record_all(closes)
      return if closes.empty?

      upsert_all(closes, unique_by: UNIQUE_INDEX, update_only: %i[merge_request_id dismissed_at updated_at],
        record_timestamps: false)
    end
  end
end
