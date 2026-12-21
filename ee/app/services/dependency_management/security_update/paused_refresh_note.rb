# frozen_string_literal: true

module DependencyManagement
  module SecurityUpdate
    # Explains, once for each hold, why GitLab stopped updating a remediation merge request, and says once
    # on that comment that a new finding waits.
    module PausedRefreshNote
      WAITING_MARKER = '<!-- dependency_management_refresh_paused_waiting -->'

      class << self
        # @param reason [Symbol]
        # @return [String] stable across translations, so finding the note does not depend on the message text
        def marker(reason)
          "<!-- dependency_management_refresh_paused:#{reason} -->"
        end

        # @see BranchOwnership.hold_reason
        # @note Only an explanation, so a failure is tracked and never undoes the skip.
        def post_once(merge_request:, author:, reason:)
          return if current_hold_note(merge_request, author, reason)

          note = ::Notes::CreateService.new(
            merge_request.project,
            author,
            noteable_type: merge_request.class.name,
            noteable_id: merge_request.id,
            note: "#{marker(reason)}\n\n#{message(reason)}"
          ).execute

          # A validation failure comes back as an unsaved note, not a raise.
          track(ActiveRecord::RecordInvalid.new(note), merge_request) unless note.persisted?
        rescue StandardError => e
          track(e, merge_request)
        end

        # @note Finds only the note post_once posted for this hold, so a hold with no note is left alone.
        #   The marker stays first so post_once still finds the note.
        #   Reads the marker before the last version, so a note that already has the sentence costs no Gitaly call.
        def note_waiting_finding(merge_request:, author:, reason:)
          note = last_hold_note(merge_request, author, reason)
          return if note.nil? || note.note.include?(WAITING_MARKER)
          return unless current_hold?(note, merge_request, author)

          body = "#{note.note}\n\n#{waiting_message}\n\n#{WAITING_MARKER}"
          note = ::Notes::UpdateService.new(merge_request.project, author, note: body).execute(note)

          track(ActiveRecord::RecordInvalid.new(note), merge_request) if note.errors.any?
        rescue StandardError => e
          track(e, merge_request)
        end

        private

        def current_hold_note(merge_request, author, reason)
          note = last_hold_note(merge_request, author, reason)
          note if note && current_hold?(note, merge_request, author)
        end

        # @note The reason can change inside a hold, so each reason gets one note.
        def last_hold_note(merge_request, author, reason)
          merge_request.notes.user.authored_by(author)
            .note_starting_with(marker(reason)).order_created_at_id_desc.first
        end

        # @note Only a commit by the service account ends a hold here, so a hold released without one, as by a
        #   rebase, keeps its note.
        def current_hold?(note, merge_request, author)
          last_version_at = BranchOwnership.last_bot_version_created_at(
            merge_request: merge_request, service_account: author
          )
          last_version_at.nil? || note.created_at > last_version_at
        end

        # @param reason [Symbol]
        # @return [String]
        # @note Closing is not offered as a way out, because a person's close records a dismissal.
        #   A revert adds commits, so it never releases a branch whose history GitLab cannot check.
        def message(reason)
          {
            history_unchecked: s_('DependencyManagement|GitLab stopped updating this merge request because it ' \
              'cannot check the branch history. GitLab tries again on its next run. If the branch has too many ' \
              'commits or no shared history with the target branch, merge it to end the pause. If the target ' \
              'branch no longer exists, change the target branch.'),
            human_owned: s_('DependencyManagement|GitLab stopped updating this merge request because it can no ' \
              'longer confirm that the branch holds only its own changes. To let GitLab update it again, merge ' \
              'it, or revert the commits GitLab did not write.')
          }.fetch(reason)
        end

        def waiting_message
          s_('DependencyManagement|GitLab is waiting to fix new vulnerabilities in this lockfile that this merge ' \
            'request does not cover. GitLab tries to fix them here after it can update this merge request again, ' \
            'or in a new merge request after this one is merged.')
        end

        # @param error [Exception]
        # @param merge_request [MergeRequest]
        def track(error, merge_request)
          Gitlab::ErrorTracking.track_exception(error, merge_request_id: merge_request.id)
        end
      end
    end
  end
end
