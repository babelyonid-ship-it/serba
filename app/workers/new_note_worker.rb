# frozen_string_literal: true

class NewNoteWorker # rubocop:disable Scalability/IdempotentWorker
  include ApplicationWorker

  data_consistency :always

  sidekiq_options retry: 3

  feature_category :team_planning
  prefer_calling_context_feature_category true
  urgency :high
  worker_resource_boundary :cpu
  weight 2

  # @see Notes::CreateService#new_note_worker_params
  def perform(note_id, params = {})
    Gitlab::QueryLimiting.disable!('https://gitlab.com/gitlab-org/gitlab/-/issues/497631', new_threshold: 200)

    note = Note.find_by_id(note_id)
    if note
      NotificationService.new.new_note(note) unless note.skip_notification?
      Notes::PostProcessService.new(note, client_ip: params['client_ip']).execute
    else
      Gitlab::AppLogger.error("NewNoteWorker: couldn't find note with ID=#{note_id}, skipping job")
    end
  end
end
