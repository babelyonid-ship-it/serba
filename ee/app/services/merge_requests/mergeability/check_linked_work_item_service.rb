# frozen_string_literal: true

module MergeRequests
  module Mergeability
    class CheckLinkedWorkItemService < CheckBaseService
      set_identifier :missing_linked_work_item
      set_failure_explanation N_('The merge request must have a Closes or Related link to a work item.')
      set_description 'Checks whether the merge request has a Closes or Related link to a work item.'

      def execute
        return inactive unless ::MergeRequests::LinkedWorkItemRequirement.new(merge_request.project).enforced?

        if merge_request.merge_request_issues.by_link_types(%i[closes related]).exists?
          success
        else
          failure(reason: identifier)
        end
      end

      def skip?
        false
      end

      def cacheable?
        false
      end
    end
  end
end
