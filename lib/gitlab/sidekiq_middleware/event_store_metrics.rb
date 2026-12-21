# frozen_string_literal: true

module Gitlab
  module SidekiqMiddleware
    # Records the publish-to-start lag of EventStore subscriber jobs. Workers cannot see the
    # job hash, so the lag is read here from the `created_at` that Sidekiq set at publish time.
    class EventStoreMetrics
      # @yield runs the job
      def call(worker, job, _queue)
        record_delivery_lag(worker, job) if first_attempt_of_subscriber?(worker, job)

        yield
      end

      private

      def first_attempt_of_subscriber?(worker, job)
        worker.is_a?(::Gitlab::EventStore::Subscriber) &&
          job['retry_count'].nil? &&
          job['interrupted_count'].nil?
      end

      # @note Not a true end-to-end lag. It reads low for the slow tail, because SkipJobs and PauseControl
      #   re-push jobs with a new `created_at`, ConcurrencyLimit adds back only the time spent buffered, and
      #   load-balancing retries are never recorded. For `delay:` subscriptions it includes the delay.
      def record_delivery_lag(worker, job)
        created_at = job['created_at']
        event_name, data = job['args']
        return unless created_at.is_a?(Numeric) && event_name.is_a?(String)

        lag_s = ::Gitlab::InstrumentationHelper.round_elapsed_time(Time.zone.at(created_at))
        buffering_s = ::Gitlab::InstrumentationHelper.buffering_duration_for_job(job)

        ::Gitlab::EventStore::Metrics.observe_delivery_lag(
          event_name: event_name,
          subscriber: worker.class,
          lag_s: buffering_s ? lag_s + buffering_s : lag_s,
          events_count: Array.wrap(data).size
        )
      end
    end
  end
end
