# frozen_string_literal: true

module Security
  module BlSecurity
    # Posts the note FindingsNote builds on the merge request a Business Logic Security scan belongs to.
    #
    # @note Internal when the flow opts in: until the code merges, its findings show where to attack it.
    #   A failure is tracked and never fails storing the findings.
    class FindingsNoteService
      include ::Gitlab::Utils::StrongMemoize
      include ::Gitlab::Utils::Executable

      NoteNotSavedError = Class.new(StandardError)

      def initialize(security_scan, merge_request)
        @security_scan = security_scan
        @merge_request = merge_request
      end

      def execute
        return if already_posted? || findings_note.new_findings.empty?
        # Notes::BuildService drops `internal` without an error when the author may not set it.
        return track(NoteNotSavedError.new('Security bot cannot post an internal note')) unless can_post?

        note = ::Notes::CreateService.new(project, note_author,
          noteable: merge_request, note: findings_note.to_s, internal: internal?).execute
        return note if note.persisted?

        track(NoteNotSavedError.new(note.errors.full_messages.to_sentence))
      rescue StandardError => error
        ::Gitlab::ErrorTracking.track_and_raise_for_dev_exception(error, security_scan_id: security_scan.id,
          merge_request_id: merge_request.id)
        nil
      end

      private

      attr_reader :security_scan, :merge_request

      delegate :project, to: :merge_request, private: true

      def findings_note
        FindingsNote.new(security_scan, merge_request)
      end
      strong_memoize_attr :findings_note

      def can_post?
        # The same check Notes::BuildService makes, on a note it has not built yet.
        !internal? || ::Ability.allowed?(note_author, :mark_note_as_internal,
          ::Note.new(noteable: merge_request, project: project, author: note_author))
      end

      # rubocop:disable CodeReuse/ActiveRecord -- one indexed exists? on the merge request's notes
      # @note Check, then create: two overlapping runs of one scan can both post. That race is rare and
      #   accepted, a lock is not worth it.
      def already_posted?
        marker = ::Note.sanitize_sql_like(FindingsNote.marker(security_scan))

        merge_request.notes.where(system: false, author: note_author)
          .where(::Note.arel_table[:note].matches("%#{marker}%")).exists?
      end
      # rubocop:enable CodeReuse/ActiveRecord

      def internal?
        ::Ai::Catalog::FoundationalFlow.bl_security_experimental.force_internal_findings
      end

      def track(error)
        ::Gitlab::ErrorTracking.track_exception(error, security_scan_id: security_scan.id,
          merge_request_id: merge_request.id)
        nil
      end

      def note_author
        ::Users::Internal.in_organization(project.organization).security_bot
      end
    end
  end
end
