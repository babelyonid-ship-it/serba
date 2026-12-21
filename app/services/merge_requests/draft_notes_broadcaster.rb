# frozen_string_literal: true

module MergeRequests
  # Tells a user's open merge request pages which drafts were created, updated, deleted or published.
  class DraftNotesBroadcaster
    def initialize(merge_request)
      @merge_request = merge_request
    end

    def enabled?
      Feature.enabled?(:live_draft_notes_updates, merge_request.target_project)
    end

    def broadcast(user, action:, draft_ids:)
      draft_ids = Array.wrap(draft_ids)
      return if draft_ids.empty? || !enabled?

      Noteable::NotesChannel.broadcast_to(
        [merge_request, user],
        event: 'drafts_updated',
        action: action,
        draft_ids: draft_ids
      )
    end

    private

    attr_reader :merge_request
  end
end
