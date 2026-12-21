# frozen_string_literal: true

module Ai
  module DuoWorkflows
    class ProcessAuditEventsWorker
      include ApplicationWorker

      # Retries are safe: PostgreSQL inserts use `skip_duplicates: true`, and ClickHouse
      # collapses rows with the same sort key (`id` = `cloud_event_id`) at merge time.
      # Until a merge, reads without FINAL or GROUP BY (Service Ping metrics) count duplicates.
      idempotent!
      data_consistency :sticky
      feature_category :audit_events
      urgency :low
      worker_has_external_dependencies! # ClickHouse inserts, with the flag on
      defer_on_database_health_signal :gitlab_main, [:ai_audit_events]

      # Any failure retries at 30, 60 and 120 s, then the exhausted block below drops and counts (or buffers)
      # the batch; `dead: false` keeps it out of the dead set. A longer window, or the dead set,
      # would park every failing payload in the shard's Redis, the growth this worker exists to avoid.
      RETRY_DELAYS = [30, 60, 120].freeze
      sidekiq_options retry: RETRY_DELAYS.size, dead: false
      sidekiq_retry_in { |count, _exception| RETRY_DELAYS[count] || RETRY_DELAYS.last }

      # Not a ClickHouseWorker: its pause_control parks paused jobs, with their args,
      # in Redis SharedState, which is the unbounded growth this worker avoids.
      tags :clickhouse

      # Store-only retries fail this way by design while the circuit is open or every insert slot is
      # taken, so as a RetryError they stay out of Sentry and the execution SLI. Each insert failure
      # still reaches Sentry via the circuit notifier.
      StoreBackoffRetryError = Class.new(::Gitlab::SidekiqMiddleware::RetryError)
      # Every insert slot stayed taken; nothing was sent to ClickHouse.
      StoreThrottledRetryError = Class.new(StoreBackoffRetryError)
      # Far above the usual backlog with direct inserts on. A soft cap: batches exhausting at the same time
      # each pass the check before any of them pushes, so the buffer can exceed it by a few batches.
      BUFFER_FALLBACK_MAX_PENDING = 10_000

      sidekiq_retries_exhausted do |job, exception|
        compressor = ::Gitlab::SidekiqMiddleware::SizeLimiter::Compressor
        # Sidekiq passes the raw retry payload here, so a large batch still has compressed args.
        args = compressor.compressed?(job) ? compressor.decompress(job.deep_dup) : job['args']
        event_count = Array.wrap(args.first).size
        # A store-only job's batch was streamed and logged by its first run; unless it's buffered below,
        # only the stored copy is lost.
        store_only = args[1].is_a?(Hash) && args[1]['store_only'] == true
        next if exception.is_a?(StoreThrottledRetryError) && buffer_throttled_batch(args.first)

        Gitlab::AppLogger.error(
          ::Labkit::Fields::CLASS_NAME => name,
          ::Labkit::Fields::LOG_MESSAGE => 'AI audit events dropped: retries exhausted',
          ::Labkit::Fields::ERROR_TYPE => exception&.class&.name,
          event_count: event_count,
          store_only: store_only
        )

        ::Ai::DuoWorkflows::IngestAuditEventsService::DROPPED_COUNTER
          .increment({ reason: store_only ? :store_retries_exhausted : :retries_exhausted }, event_count)
      end

      # @param serialized_events [Array<Hash>] Array of AR attribute hashes for unsaved
      #   AuditEvents::AiAuditEvent objects, produced by the service before enqueuing.
      # @param options [Hash] `'store_only' => true` retries the store for a batch that a first
      #   run already streamed and logged.
      def perform(serialized_events, options = {})
        return if serialized_events.blank?

        audit_events = serialized_events.map { |attrs| ::AuditEvents::AiAuditEvent.new(attrs) }
        store_only = options['store_only'] == true
        log_extra_metadata_on_done(:ai_audit_events_count, audit_events.size)
        log_extra_metadata_on_done(:store_only, store_only)

        ::AuditEvents::AiAuditEvents::WriteService
          .new(audit_events, store_only: store_only, continue_on_store_error: true, direct_clickhouse_insert: true)
          .execute
      rescue ::AuditEvents::AiAuditEvents::WriteService::StoreError => e
        # A store-only job lets Sidekiq retry it; exhaustion is handled by the block above.
        raise backoff_retry_error(e.original), e.message if store_only && backoff_error?(e.original)
        raise e.original if store_only

        # The batch is streamed and logged, so retry the store alone rather than the whole job.
        log_extra_metadata_on_done(:store_error_class, e.original.class.name)
        self.class.perform_in(RETRY_DELAYS.first, serialized_events, { 'store_only' => true })
      end

      class << self
        private

        # @note Only while the circuit is closed and the buffer is small, so a slow or failing ClickHouse
        #   can't grow Redis without bound.
        def buffer_throttled_batch(serialized_events)
          audit_events = Array.wrap(serialized_events).map { |attrs| ::AuditEvents::AiAuditEvent.new(attrs) }
          return false unless buffer_fallback_allowed?(audit_events.size)

          ::AuditEvents::AiAuditEvents::WriteService
            .new(audit_events, store_only: true, continue_on_store_error: true)
            .execute

          buffer_fallback_counter.increment({}, audit_events.size)
          Gitlab::AppLogger.info(
            ::Labkit::Fields::CLASS_NAME => name,
            ::Labkit::Fields::LOG_MESSAGE => 'AI audit events stored after insert slots stayed taken',
            event_count: audit_events.size
          )

          true
        rescue StandardError => e
          # An error escaping this block would discard the batch without the drop log and counter.
          Gitlab::ErrorTracking.track_exception(e.try(:original) || e, class_name: name)

          false
        ensure
          # This block runs after the server middleware, including the one that clears this per job.
          ::BatchLoader::Executor.clear_current
        end

        def buffer_fallback_allowed?(event_count)
          Feature.enabled?(:ai_audit_events_buffer_throttled_batches, :instance, type: :ops) &&
            ::AuditEvents::AiAuditEvents::ClickHouseIngest.available? &&
            ::ClickHouse::WriteBuffer.pending(::AuditEvents::AiAuditEvent::CLICKHOUSE_TABLE_NAME) + event_count <=
              BUFFER_FALLBACK_MAX_PENDING
        end

        def buffer_fallback_counter
          Gitlab::Metrics.counter(
            :gitlab_ai_audit_events_buffer_fallback_total,
            'AI audit events written to the ClickHouse write buffer after their insert slots stayed taken'
          )
        end
      end

      private

      def backoff_retry_error(error)
        return StoreThrottledRetryError if error.is_a?(::AuditEvents::AiAuditEvents::ClickHouseIngest::ThrottledError)

        StoreBackoffRetryError
      end

      def backoff_error?(error)
        ::AuditEvents::AiAuditEvents::ClickHouseIngest::BACKOFF_ERRORS.any? { |klass| error.is_a?(klass) }
      end
    end
  end
end
