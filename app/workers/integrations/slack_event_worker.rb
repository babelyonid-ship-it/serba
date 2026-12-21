# frozen_string_literal: true

module Integrations
  class SlackEventWorker
    include ApplicationWorker

    EVENTS = {
      'app_home_opened' => SlackEvents::AppHomeOpenedService,
      'app_mention' => SlackEvents::AppMentionedService,
      # 1:1 DMs arrive as `message` events with channel_type `im`;
      # SlackEventService only routes those here.
      'message' => SlackEvents::AgentDmService
    }.freeze

    # Slack transcribes a clip a few seconds after posting it, often after the event arrives.
    # Sidekiq adds up to rand(10) * (count + 1) seconds of jitter to each delay, so the last check
    # comes 60 to 150 seconds after the mention, about 105 seconds on average.
    TRANSCRIPT_RETRY_DELAYS = [5, 10, 15, 30].freeze

    # Marks the job that runs the event a last time without waiting for a transcript.
    TRANSCRIPT_WAIT_OVER = 'transcript_wait_over'

    feature_category :external_agents
    data_consistency :delayed
    urgency :low
    deduplicate :until_executed
    idempotent!
    worker_has_external_dependencies!

    sidekiq_retry_in do |count, exception|
      next unless exception.is_a?(::Integrations::SlackVoiceClips::TranscriptPendingError)

      TRANSCRIPT_RETRY_DELAYS.fetch(count, :kill)
    end

    # The user still gets an answer; the agent is told a clip Slack is still transcribing is still processing.
    # The last run is a new job, since this hook runs after the server middleware has torn down
    # the job's context. It keeps the mention's correlation ID.
    sidekiq_retries_exhausted do |job, exception|
      next unless exception.is_a?(::Integrations::SlackVoiceClips::TranscriptPendingError)

      Labkit::Correlation::CorrelationId.use_id(job['correlation_id']) do
        perform_async(job['args'].first.merge(TRANSCRIPT_WAIT_OVER => true))
      end
      # Keeps the job out of the dead set, since the last run answers the user.
      :discard
    rescue StandardError => e
      # Sidekiq only logs a raise from this hook.
      Gitlab::ErrorTracking.track_exception(e, slack_event_id: job.dig('args', 0, 'params', 'event_id'))
    end

    def self.event?(slack_event)
      EVENTS.key?(slack_event)
    end

    def perform(args)
      args = args.with_indifferent_access
      wait_for_transcript = !args[TRANSCRIPT_WAIT_OVER]

      log_extra_metadata_on_done(:slack_event, args[:slack_event])
      log_extra_metadata_on_done(:slack_user_id, args.dig(:params, :event, :user))
      log_extra_metadata_on_done(:slack_workspace_id, args.dig(:params, :team_id))

      unless self.class.event?(args[:slack_event])
        Sidekiq.logger.error(
          message: 'Unknown slack_event',
          slack_event: args[:slack_event]
        )

        return
      end

      # Ensure idempotency by taking out an exclusive lease keyed to `params.event_id`.
      # The `event_id` is "a unique identifier for this specific event, globally unique
      # across all workspaces" and guaranteed to be present as part of the Slack event JSON schema.
      # See https://api.slack.com/types/event.
      lease = Gitlab::ExclusiveLease.new("slack_event:#{args[:params][:event_id]}", timeout: 1.hour.to_i)
      return unless lease.try_obtain

      service_class = EVENTS[args[:slack_event]]
      # Only AppMentionedService and its subclasses wait for transcripts, so only they take the option.
      service = if wait_for_transcript
                  service_class.new(args[:params])
                else
                  service_class.new(args[:params], wait_for_transcript: false)
                end

      response = service.execute

      lease.cancel if response.error?
    rescue StandardError => e
      lease.cancel
      raise e
    end
  end
end
