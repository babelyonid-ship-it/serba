# frozen_string_literal: true

module Ai
  module DuoWorkflows
    module CodeReview
      class ResetReviewService
        include ::Gitlab::Utils::Executable
        include ::Gitlab::Utils::StrongMemoize

        def initialize(merge_request, error_message:)
          @merge_request = merge_request
          @error_message = error_message
        end

        def execute
          if review_submitted?
            return ServiceResponse.error(message: 'Review already submitted', reason: :review_already_submitted)
          end

          progress_note = merge_request.duo_code_review_progress_note

          if progress_note.blank? && reviewer&.unreviewed?
            return ServiceResponse.error(message: 'No review in progress', reason: :review_not_in_progress)
          end

          post_error_comment if progress_note.present?
          update_reviewer_state_service.execute(merge_request, 'review_failed')
          progress_note&.destroy

          ServiceResponse.success
        end

        private

        attr_reader :merge_request, :error_message

        def review_submitted?
          reviewer.present? && %w[review_started unreviewed].exclude?(reviewer.state)
        end

        def reviewer
          merge_request.find_reviewer(duo_code_review_bot)
        end
        strong_memoize_attr :reviewer

        def post_error_comment
          ::Notes::CreateService.new(
            merge_request.project,
            duo_code_review_bot,
            noteable: merge_request,
            note: error_message
          ).execute

          TodoService.new.new_review(merge_request, duo_code_review_bot)
        end

        def update_reviewer_state_service
          ::MergeRequests::UpdateReviewerStateService.new(
            project: merge_request.project,
            current_user: duo_code_review_bot
          )
        end

        def duo_code_review_bot
          ::Users::Internal.in_organization(merge_request.project.organization_id).duo_code_review_bot
        end
        strong_memoize_attr :duo_code_review_bot
      end
    end
  end
end
