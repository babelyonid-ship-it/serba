# frozen_string_literal: true

module Integrations
  # Reads the transcripts Slack attaches to audio and video clips recorded in the Slack client.
  # Every method takes a Slack message with string keys, from an event or the Web API.
  module SlackVoiceClips
    CLIP_SUBTYPES = %w[slack_audio slack_video].freeze
    COMPLETE_STATUS = 'complete'
    # Slack reports `fatal` for a clip without enough speech to transcribe.
    FINAL_STATUSES = [COMPLETE_STATUS, 'failed', 'fatal'].freeze
    # Raised while Slack is still transcribing, so SlackEventWorker runs the event again shortly.
    TranscriptPendingError = Class.new(::Gitlab::SidekiqMiddleware::RetryError)

    # Slack's file IDs, such as F0123ABCDEF. Other values are dropped, since the ID ends up inside a prompt tag.
    FILE_ID = /\A[A-Z0-9]+\z/

    # transcript is nil when Slack has no usable transcript, so the agent can still tell a clip was shared.
    # processing is true while Slack is still transcribing, so the agent is not told the clip has no transcript.
    Clip = Struct.new(:file_id, :transcript, :truncated, :processing, keyword_init: true)

    class << self
      def any?(message)
        clip_files(message).any?
      end

      # @note Any status but a final one counts as pending; the caller caps the wait.
      #   Slack attaches `transcription` as soon as it starts, so a clip without one never gets a transcript,
      #   like a clip in a language or region Slack cannot transcribe. Neither is pending.
      def pending?(message)
        clip_files(message).any? { |file| pending_file?(file) }
      end

      def clips(message)
        clip_files(message).map do |file|
          transcription = file['transcription']
          complete = transcription.is_a?(Hash) && transcription['status'] == COMPLETE_STATUS
          text = transcription.dig('preview', 'content').to_s.strip.presence if complete

          Clip.new(
            file_id: file['id'].to_s.match?(FILE_ID) ? file['id'] : nil,
            transcript: text,
            truncated: text.present? && transcription.dig('preview', 'has_more') == true,
            processing: pending_file?(file)
          )
        end
      end

      private

      def pending_file?(file)
        return false if file['is_transcription_region_supported'] == false

        transcription = file['transcription']
        return false unless transcription.is_a?(Hash)

        FINAL_STATUSES.exclude?(transcription['status'])
      end

      def clip_files(message)
        Array.wrap(message['files']).select { |file| file.is_a?(Hash) && CLIP_SUBTYPES.include?(file['subtype']) }
      end
    end
  end
end
