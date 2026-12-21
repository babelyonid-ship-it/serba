# frozen_string_literal: true

module Gitlab
  module EventStore
    # Counts the events in subscriber jobs that ran out of retries, which that subscriber never handles.
    module DeathHandler
      class << self
        def handler(job, _exception)
          subscriber = job['class'].to_s.safe_constantize
          return unless subscriber.is_a?(Class) && subscriber.include?(::Gitlab::EventStore::Subscriber)

          # Death handlers get the job parsed from the original payload, so its arguments may still be compressed.
          job = job.deep_dup.tap { |j| ::Gitlab::SidekiqMiddleware::SizeLimiter::Compressor.decompress(j) }

          event_name, data = job['args']
          return unless event_class?(event_name)

          ::Gitlab::EventStore::Metrics.count_dead_events(
            event_name: event_name, subscriber: subscriber, events_count: Array.wrap(data).size
          )
        end

        private

        def event_class?(event_name)
          event_class = event_name.to_s.safe_constantize

          event_class.is_a?(Class) && event_class < ::Gitlab::EventStore::Event
        end
      end
    end
  end
end
