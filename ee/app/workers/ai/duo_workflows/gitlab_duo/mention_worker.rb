# frozen_string_literal: true

module Ai
  module DuoWorkflows
    module GitlabDuo
      # Runs an @GitLabDuo issue mention outside NewNoteWorker, so starting the session can't retry the comment's
      # notifications. Not retried: a failure after the session is created would otherwise start a second one.
      class MentionWorker # rubocop:disable Scalability/IdempotentWorker -- running twice starts two sessions
        include ApplicationWorker

        feature_category :duo_chat
        urgency :low
        data_consistency :sticky
        worker_has_external_dependencies!
        sidekiq_options retry: false
        defer_on_database_health_signal :gitlab_main_org, [:notes, :duo_workflows_workflows], 1.minute

        def perform(note_id)
          note = Note.find_by_id(note_id)
          return unless note

          MentionService.new(note).execute
        end
      end
    end
  end
end
