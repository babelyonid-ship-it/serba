# frozen_string_literal: true

module Ai
  module DuoWorkflows
    module CodeReview
      class TimeoutWorker
        include ::ApplicationWorker

        SUPERSEDED_MARGIN = 5.seconds

        idempotent!
        worker_resource_boundary :cpu
        urgency :low
        feature_category :dap_code_review
        data_consistency :always
        # Skips the WAL archive queue indicator: these few writes add almost no WAL, so waiting only delays users.
        defer_on_database_health_signal :gitlab_main,
          indicators: [
            ::Gitlab::Database::HealthStatus::Indicators::PatroniApdex,
            ::Gitlab::Database::HealthStatus::Indicators::WalRate
          ]

        def perform(merge_request_id)
          merge_request = MergeRequest.find_by_id(merge_request_id)
          return unless merge_request

          with_context(organization: merge_request.project.organization) do
            next if superseded?(merge_request)

            result = ResetReviewService.execute(
              merge_request,
              error_message: ::Gitlab::Duo::CodeReview::Messages.timeout_error
            )
            log_timeout_reset(merge_request) if result.success?
          end
        rescue StandardError => error
          Gitlab::ErrorTracking.track_exception(
            error,
            merge_request_id: merge_request_id,
            Labkit::Fields::GL_ORGANIZATION_ID => (merge_request.project.organization_id if merge_request)
          )
        end

        private

        def superseded?(merge_request)
          latest_review_flow = merge_request.duo_workflows.code_reviews.ordered_by_id_desc.first
          return false unless latest_review_flow

          timeout = ::Ai::DuoWorkflows::CodeReview::ReviewMergeRequestService::TIMEOUT_DURATION

          latest_review_flow.created_at > (timeout - SUPERSEDED_MARGIN).ago
        end

        def log_timeout_reset(merge_request)
          Gitlab::AppLogger.info(
            message: "Duo Code Review Flow timed out and was reset",
            event: "duo_code_review_flow_timeout_reset",
            unit_primitive: 'review_merge_request',
            merge_request_id: merge_request.id,
            Labkit::Fields::GL_PROJECT_ID => merge_request.project.id,
            Labkit::Fields::GL_ORGANIZATION_ID => merge_request.project.organization_id
          )
        end
      end
    end
  end
end
