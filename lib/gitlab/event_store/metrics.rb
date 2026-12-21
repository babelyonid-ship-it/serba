# frozen_string_literal: true

module Gitlab
  module EventStore
    # Prometheus metrics for EventStore, modelled on the publish, fan-out and
    # end-to-end latency metrics that Kafka and NATS expose.
    module Metrics
      # Mirrors LabKit v2 (Go) `metrics.DurationBuckets`, so quantiles compare with the Go event services.
      # labkit-ruby has no bucket presets.
      LABKIT_DURATION_BUCKETS = [0.1, 0.5, 1, 10, 60].freeze
      PUBLISH_DURATION_BUCKETS = (LABKIT_DURATION_BUCKETS + [0.001, 0.005, 0.01, 0.025, 0.05]).sort.freeze
      DELIVERY_LAG_BUCKETS = (LABKIT_DURATION_BUCKETS + [0.01, 0.025, 0.05, 300]).sort.freeze

      MEMOIZED_METRICS = %i[
        published_counter publish_duration_histogram dispatches_counter delivery_lag_histogram
        handled_counter dead_events_counter
      ].freeze
      private_constant :MEMOIZED_METRICS

      class << self
        include Gitlab::Utils::StrongMemoize

        def observe_publish(event_class:, events_count:, duration_s:)
          record do
            labels = { event: event_class.name }

            published_counter.increment(labels, events_count) if emit_counters?
            publish_duration_histogram.observe(labels, duration_s) if emit_histograms?
          end

          nil
        end

        def count_dispatch(event_class:, subscriber:, status:, events_count: 1)
          return if events_count <= 0

          record do
            next unless emit_counters?

            dispatches_counter.increment(
              subscriber_labels(event_class.name, subscriber).merge(status: status),
              events_count
            )
          end

          nil
        end

        def observe_delivery_lag(event_name:, subscriber:, lag_s:, events_count: 1)
          record do
            next unless emit_histograms?

            labels = subscriber_labels(event_name, subscriber)

            events_count.times { delivery_lag_histogram.observe(labels, lag_s) }
          end

          nil
        end

        def count_handled(event_name:, subscriber:, events_count:)
          return if events_count <= 0

          record do
            next unless emit_counters?

            handled_counter.increment(subscriber_labels(event_name, subscriber), events_count)
          end

          nil
        end

        def count_dead_events(event_name:, subscriber:, events_count:)
          return if events_count <= 0

          record do
            next unless emit_counters?

            dead_events_counter.increment(subscriber_labels(event_name, subscriber), events_count)
          end

          nil
        end

        # @note Specs call this after every example: memoized metrics outlive registry resets and test doubles.
        def reset!
          MEMOIZED_METRICS.each { |name| clear_memoization(name) }

          nil
        end

        private

        # @note A failed metric write must not stop the event reaching the remaining subscribers.
        # @yield the metric writes
        def record
          yield

          nil
        rescue StandardError => e
          Gitlab::ErrorTracking.track_and_raise_for_dev_exception(e)

          nil
        end

        # @note Urgency belongs to the subscriber, not the event, so it adds no series.
        def subscriber_labels(event_name, subscriber)
          { event: event_name, subscriber: subscriber.name, urgency: subscriber.get_urgency.to_s }
        end

        # @note Not memoized, so toggling the ops flag takes effect without a restart.
        def emit_counters?
          Feature.enabled?(:emit_event_store_counter_metrics, :instance, type: :ops)
        end

        # @note Not memoized, so toggling the ops flag takes effect without a restart.
        def emit_histograms?
          Feature.enabled?(:emit_event_store_histogram_metrics, :instance, type: :ops)
        end

        # @note Memoized because every Gitlab::Metrics lookup takes a global lock and checks the metrics directory.
        def published_counter
          ::Gitlab::Metrics.counter(
            :gitlab_event_store_events_published_total,
            'Events published to EventStore'
          )
        end
        strong_memoize_attr :published_counter

        def publish_duration_histogram
          ::Gitlab::Metrics.histogram(
            :gitlab_event_store_publish_duration_seconds,
            'Seconds a publish call takes to dispatch its events to every subscription',
            {},
            PUBLISH_DURATION_BUCKETS
          )
        end
        strong_memoize_attr :publish_duration_histogram

        def dispatches_counter
          ::Gitlab::Metrics.counter(
            :gitlab_event_store_dispatches_total,
            'Events dispatched to an EventStore subscriber, by outcome'
          )
        end
        strong_memoize_attr :dispatches_counter

        def delivery_lag_histogram
          ::Gitlab::Metrics.histogram(
            :gitlab_event_store_delivery_lag_seconds,
            'Seconds from publishing an event to the start of the first subscriber job attempt',
            {},
            DELIVERY_LAG_BUCKETS
          )
        end
        strong_memoize_attr :delivery_lag_histogram

        def handled_counter
          ::Gitlab::Metrics.counter(
            :gitlab_event_store_events_handled_total,
            'Events an EventStore subscriber job handled successfully'
          )
        end
        strong_memoize_attr :handled_counter

        def dead_events_counter
          ::Gitlab::Metrics.counter(
            :gitlab_event_store_dead_events_total,
            'Events in EventStore subscriber jobs that ran out of retries'
          )
        end
        strong_memoize_attr :dead_events_counter
      end
    end
  end
end
