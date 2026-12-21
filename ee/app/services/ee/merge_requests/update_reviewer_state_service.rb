# frozen_string_literal: true

module EE
  module MergeRequests
    module UpdateReviewerStateService
      extend ::Gitlab::Utils::Override

      private

      # @note A bypass covers only the change requests that exist when it is set, so a new one removes it.
      override :create_requested_changes
      def create_requested_changes(merge_request)
        remove_override_requested_changes(merge_request)

        super
      end

      def remove_override_requested_changes(merge_request)
        return unless ::MergeRequests::RequestedChangesBypass.new(merge_request).remove

        ::SystemNoteService.override_removed_by_requested_changes(merge_request, current_user)
      end
    end
  end
end
