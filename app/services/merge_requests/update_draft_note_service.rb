# frozen_string_literal: true

module MergeRequests
  class UpdateDraftNoteService < ::DraftNotes::BaseService
    def execute(draft_note)
      draft_note.assign_attributes(params)

      unless draft_note.save
        return ServiceResponse.error(
          message: draft_note.errors.full_messages.to_sentence,
          payload: { draft_note: draft_note }
        )
      end

      MergeRequests::DraftNotesBroadcaster.new(merge_request)
        .broadcast(current_user, action: 'updated', draft_ids: draft_note.id)

      ServiceResponse.success(payload: { draft_note: draft_note })
    end
  end
end
