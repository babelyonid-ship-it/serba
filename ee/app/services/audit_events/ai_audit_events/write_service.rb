# frozen_string_literal: true

module AuditEvents
  module AiAuditEvents
    # Stores, streams, and logs a batch of unsaved AI audit events.
    #
    # - store_only retries the store alone, for a batch a first run already streamed and logged.
    # - continue_on_store_error streams and logs the batch even when the store fails, then raises StoreError.
    #   Off by default, so other callers keep failing before streaming.
    # - direct_clickhouse_insert, with ai_audit_events_direct_clickhouse_insert on, inserts into ClickHouse
    #   directly instead of the write buffer. The insert slots are sized for ProcessAuditEventsWorker, so other
    #   callers that opt in also set buffer_on_backoff.
    # - buffer_on_backoff tries for an insert slot once, and buffers the batch when the direct insert backs off
    #   before sending it.
    class WriteService
      # Raised after the batch was streamed and logged, so the caller can retry the store alone.
      class StoreError < StandardError
        attr_reader :original

        def initialize(original)
          @original = original
          super("#{original.class}: #{original.message}")
        end
      end

      PG_FALLBACK_COUNTER = Gitlab::Metrics.counter(
        :gitlab_ai_audit_events_pg_fallback_total,
        'AI audit events stored via PostgreSQL fallback instead of ClickHouse'
      )

      # Counts events enqueued to the Redis write buffer (not yet persisted to CH).
      # Direct inserts count in STORED_COUNTER{store="clickhouse"} instead.
      BUFFERED_COUNTER = Gitlab::Metrics.counter(
        :gitlab_ai_audit_events_buffered_total,
        'AI audit events enqueued to the ClickHouse write buffer (Redis)'
      )

      STORED_COUNTER = Gitlab::Metrics.counter(
        :gitlab_ai_audit_events_stored_total,
        'AI audit events written to PostgreSQL or ClickHouse; a retried job counts them again'
      )

      def initialize(
        audit_events, store_only: false, continue_on_store_error: false, direct_clickhouse_insert: false,
        buffer_on_backoff: false)
        @audit_events = audit_events
        @store_only = store_only
        @continue_on_store_error = continue_on_store_error
        @direct_clickhouse_insert = direct_clickhouse_insert
        @buffer_on_backoff = buffer_on_backoff
      end

      def execute
        return if audit_events.blank?

        storable_events = audit_events.select { |event| store_event?(event) }
        store_error = store_audit_events(storable_events)
        raise store_error if store_error && !store_only && !continue_on_store_error

        unless store_only
          stream_audit_events
          log_audit_events(storable_events)
        end

        raise StoreError, store_error if store_error

        schedule_compliance_violation_detection(storable_events)
      end

      private

      attr_reader :audit_events, :store_only, :continue_on_store_error, :direct_clickhouse_insert, :buffer_on_backoff

      # @return [Exception, nil] the store's error when the insert failed
      def store_audit_events(storable_events)
        return if storable_events.empty?
        return store_audit_events_in_clickhouse(storable_events) if ::Gitlab::ClickHouse.globally_enabled_for_analytics?

        ::AuditEvents::AiAuditEvent.bulk_insert!(
          storable_events,
          skip_duplicates: true,
          unique_by: %i[cloud_event_id created_at]
        )

        PG_FALLBACK_COUNTER.increment({}, storable_events.size)
        # skip_duplicates: true means the unique index on (cloud_event_id, created_at)
        # silently ignores duplicates on retry - rows cannot be double-written; this
        # counts persistence attempts rather than guaranteed new rows.
        STORED_COUNTER.increment({ store: :postgresql }, storable_events.size)

        nil
      rescue ActiveRecord::ActiveRecordError => e
        e
      rescue StandardError => e
        # With the opt-in, an unexpected error is a store failure too, so it can't skip streaming and logging.
        raise unless continue_on_store_error

        e
      end

      def store_audit_events_in_clickhouse(storable_events)
        # Per-job actor, so the flag can roll out by percentage of jobs rather than all at once.
        if direct_clickhouse_insert &&
            Feature.enabled?(:ai_audit_events_direct_clickhouse_insert, Feature.current_request)
          insert_into_clickhouse(storable_events)
        else
          buffer_for_clickhouse(storable_events)
        end

        nil
      rescue *::AuditEvents::AiAuditEvents::ClickHouseIngest::INSERT_ERRORS => e
        e
      end

      def insert_into_clickhouse(storable_events)
        stored = ::AuditEvents::AiAuditEvents::ClickHouseIngest.insert(storable_events, slot_attempts: slot_attempts)
        STORED_COUNTER.increment({ store: :clickhouse }, stored)
      rescue *::AuditEvents::AiAuditEvents::ClickHouseIngest::BACKOFF_ERRORS
        raise unless buffer_on_backoff

        buffer_for_clickhouse(storable_events)
      end

      def slot_attempts
        buffer_on_backoff ? 1 : ::AuditEvents::AiAuditEvents::ClickHouseIngest::SLOT_ATTEMPTS
      end

      def buffer_for_clickhouse(storable_events)
        buffered = storable_events.count(&:store_to_clickhouse)
        BUFFERED_COUNTER.increment({}, buffered)
      end

      def store_event?(audit_event)
        storage_decisions[[audit_event.project_id, audit_event.namespace_id, gated_source(audit_event)]]
      end

      # @note With the gate off the source is not read, so no session lookup runs.
      def gated_source(audit_event)
        event_source(audit_event) if session_gates[[audit_event.project_id, audit_event.namespace_id]]
      end

      def session_gates
        @session_gates ||= Hash.new do |gates, (project_id, namespace_id)|
          resource = storage_resources[[project_id, namespace_id]]
          gates[[project_id, namespace_id]] =
            resource.present? && ::Ai::Governance::AgentGovernance.session_gate_enabled?(resource)
        end
      end

      # Each scope and source resolves at most once per batch.
      def storage_decisions
        @storage_decisions ||= Hash.new do |decisions, (project_id, namespace_id, source)|
          decisions[[project_id, namespace_id, source]] = storage_enabled?(project_id, namespace_id, source)
        end
      end

      def storage_enabled?(project_id, namespace_id, source)
        ::AuditEvents::AiAuditEvents::Settings.storage_enabled?(
          storage_resources[[project_id, namespace_id]], source: source
        )
      end

      def event_source(audit_event)
        ::AuditEvents::AiAuditEvents::Settings.event_source(
          governance_session_id: audit_event.ai_governance_session_id
        ) { |session_id| session_sources[session_id]&.to_sym }
      end

      # @note Only called for an event with a session, so the ID list is never empty.
      def session_sources
        @session_sources ||= ::Ai::Governance::Session.sources_by_id(
          audit_events.filter_map(&:ai_governance_session_id).uniq
        )
      end

      def storage_resources
        @storage_resources ||= Hash.new do |resources, (project_id, namespace_id)|
          resources[[project_id, namespace_id]] =
            if project_id
              Project.find_by_id(project_id)
            elsif namespace_id
              Namespace.find_by_id(namespace_id)
            end
        end
      end

      def stream_audit_events
        entries = audit_events.map do |audit_event|
          ::AuditEvents::AiAuditEvents::Streamer::Entry.new(
            audit_event: audit_event,
            container: storage_resources[[audit_event.project_id, audit_event.namespace_id]],
            source: gated_source(audit_event)
          )
        end

        ::AuditEvents::AiAuditEvents::Streamer.stream(entries)
      end

      # @note Runs only once the events are stored, so a violation always points at an event someone can
      #   open. Detection is a side effect and must never fail the write that triggered it.
      def schedule_compliance_violation_detection(storable_events)
        return if storable_events.empty?

        ::AuditEvents::AiAuditEvents::ComplianceViolationScheduler.new(storable_events).execute
      rescue StandardError => e
        ::Gitlab::ErrorTracking.track_exception(e)
      end

      def log_audit_events(storable_events)
        logger = ::Gitlab::AuditJsonLogger.build

        storable_events.each do |audit_event|
          logger.info(
            event_name: audit_event.event_name,
            cloud_event_id: audit_event.cloud_event_id,
            author_id: audit_event.author_id,
            Labkit::Fields::REMOTE_IP => audit_event.ip_address.to_s,
            workflow_id: audit_event.workflow_id,
            project_id: audit_event.project_id,
            namespace_id: audit_event.namespace_id,
            details: audit_event.details,
            created_at: audit_event.created_at&.iso8601
          )
        end
      end
    end
  end
end
