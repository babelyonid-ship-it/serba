# frozen_string_literal: true

module Gitlab
  module GithubImport
    module Importer
      module Events
        # Imports a dismissed pull request review as a note by the user who dismissed it, with their reason.
        # GitHub keeps the reason and the dismisser only on this event, not on the review.
        class ReviewDismissed < BaseImporter
          def execute(issue_event)
            return unless merge_request_event?(issue_event)

            note = Representation::Note.from_json_hash(
              noteable_id: issue_event.issuable_id,
              noteable_type: issue_event.issuable_type,
              author: issue_event.actor&.to_hash,
              note: note_body(issue_event),
              created_at: issue_event.created_at,
              updated_at: issue_event.created_at,
              note_id: issue_event.id
            )

            importer = NoteImporter.new(note, project, client)
            importer.execute
            after_note_import(issue_event, importer)
            importer.imported_note_id
          end

          private

          def after_note_import(issue_event, importer); end

          def note_body(issue_event)
            dismissed_review = issue_event.dismissed_review || {}
            state = dismissed_review[:state].presence
            commit_sha = dismissed_review[:dismissal_commit_id].presence
            header = state ? "**Review dismissed:** #{state.humanize}" : '**Review dismissed**'
            # A commit means GitHub dismissed the review as stale when the actor pushed, not by hand.
            stale_note = "Dismissed as stale by commit #{commit_sha}." if commit_sha

            [header, dismissed_review[:dismissal_message].presence, stale_note].compact.join("\n\n")
          end
        end
      end
    end
  end
end

Gitlab::GithubImport::Importer::Events::ReviewDismissed.prepend_mod
