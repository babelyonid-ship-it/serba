# frozen_string_literal: true

module Integrations
  module SlackEvents
    class AgentDmService < AppMentionedService
      def execute
        return ServiceResponse.success if bot_message? || (subtype_message? && !voice_clip_share?)

        super
      end

      private

      def bot_message?
        slack_event[:bot_id].present?
      end

      def subtype_message?
        return false if slack_event[:subtype] == 'file_share' && Feature.enabled?(:slack_duo_mcp_file_read, :instance)

        slack_event[:subtype].present?
      end

      def voice_clip_share?
        slack_event[:subtype] == 'file_share' && SlackVoiceClips.any?(slack_event)
      end
    end
  end
end
