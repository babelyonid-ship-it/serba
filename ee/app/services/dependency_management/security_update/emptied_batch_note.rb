# frozen_string_literal: true

module DependencyManagement
  module SecurityUpdate
    # Explains why GitLab closed a batch merge request whose lockfile has no findings left.
    module EmptiedBatchNote
      class << self
        # @note Only an explanation, so a failure is tracked and never undoes the close.
        def post(merge_request:, author:)
          note = ::Notes::CreateService.new(
            merge_request.project,
            author,
            noteable_type: merge_request.class.name,
            noteable_id: merge_request.id,
            note: message
          ).execute

          # A validation failure comes back as an unsaved note, not a raise.
          track(ActiveRecord::RecordInvalid.new(note), merge_request) unless note.persisted?
        rescue StandardError => e
          track(e, merge_request)
        end

        private

        def message
          s_('DependencyManagement|GitLab closed this merge request because this lockfile has no vulnerabilities ' \
            'left for auto-remediation to fix. GitLab fixes a vulnerability that is not dismissed or resolved, has a ' \
            'fix available, and is at or above the severity threshold. If GitLab finds one, it opens a new merge ' \
            'request. To keep this merge request, reopen it.')
        end

        def track(error, merge_request)
          Gitlab::ErrorTracking.track_exception(error, merge_request_id: merge_request.id)
        end
      end
    end
  end
end
