# frozen_string_literal: true

module MergeRequests
  class RequestedChangesBypass
    def initialize(merge_request)
      @merge_request = merge_request
    end

    def remove
      removed = ::MergeRequest.id_in(merge_request.id)
        .where(override_requested_changes: true)
        .update_all(override_requested_changes: false)
      return false if removed == 0

      merge_request.override_requested_changes = false
      merge_request.clear_attribute_changes([:override_requested_changes])
      true
    end

    private

    attr_reader :merge_request
  end
end
