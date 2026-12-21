# frozen_string_literal: true

module MergeRequests
  module RiskAssessments
    # Copies the completed risk assessment of the merged diff to the final risk assessments, because
    # risk assessments are dropped 6 months after they are created.
    class StoreFinalService
      include Gitlab::Utils::StrongMemoize

      COPIED_ATTRIBUTES = %i[
        merge_request_id project_id duo_workflow_id changed_files_count assessed_files_count risk_level
        schema_version head_sha patch_id_sha criteria_digest criteria results
      ].freeze

      def initialize(merge_request)
        @merge_request = merge_request
      end

      def execute
        return ServiceResponse.error(message: 'Merge request is not merged') unless merge_request.merged?
        return ServiceResponse.error(message: 'Merge request has no merge time') unless merged_at
        return ServiceResponse.error(message: 'No completed risk assessment of the merged diff') unless risk_assessment

        FinalRiskAssessment.create!(
          **risk_assessment.slice(*COPIED_ATTRIBUTES), merged_at: merged_at, assessed_at: risk_assessment.completed_at
        )

        ServiceResponse.success
      rescue ActiveRecord::RecordNotUnique
        ServiceResponse.success
      end

      private

      attr_reader :merge_request

      # @note MergeRequest#merged_at falls back to other timestamps, and the final risk assessment is read
      #   by this value.
      def merged_at
        merge_request.metrics&.merged_at
      end

      def risk_assessment
        patch_id_sha = merge_request.merge_request_diff.patch_id_sha
        return unless patch_id_sha

        RiskAssessment.for_merge_request(merge_request).latest_completed_for_patch_id(patch_id_sha)
      end
      strong_memoize_attr :risk_assessment
    end
  end
end
