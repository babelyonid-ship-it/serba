# frozen_string_literal: true

module AuditEvents
  module AiAuditEvents
    class Streamer
      Entry = Data.define(:audit_event, :container, :source)

      def self.stream(entries)
        new(entries).execute
      end

      def initialize(entries)
        @entries = entries
        @streaming_enabled = {}
        @destinations = {}
      end

      def execute
        return if ::Gitlab::SilentMode.enabled?

        @entries.each do |entry|
          next unless stream?(entry)

          ::AuditEvents::AiAuditEventStreamingWorker.perform_async(entry.audit_event.streaming_json)
        end
      end

      private

      # A batch resolves the setting once per scope and source, and destinations once per scope and event name.
      def stream?(entry)
        ai_audit_event = entry.audit_event
        scope = [ai_audit_event.project_id, ai_audit_event.namespace_id]
        enabled = @streaming_enabled.fetch(scope + [entry.source]) do |key|
          @streaming_enabled[key] = ::AuditEvents::AiAuditEvents::Settings.streaming_enabled?(
            entry.container, source: entry.source
          )
        end
        return false unless enabled

        @destinations.fetch(scope + [ai_audit_event.event_name]) do |key|
          @destinations[key] = destinations?(ai_audit_event)
        end
      end

      # The same check other audit events make before they enqueue a streaming job, in
      # AuditEvents::CommonAuditEventStreamable#can_stream_to_external_destination?
      def destinations?(ai_audit_event)
        ::AuditEvents::ExternalDestinationStreamer.new(ai_audit_event.event_name, ai_audit_event).streamable?
      end
    end
  end
end
