# frozen_string_literal: true

module Gitlab
  module Instrumentation
    class IamService
      extend RequestStoreCounters

      CALL_COUNT = :iam_service_call_count
      CALL_DURATION = :iam_service_call_duration

      class << self
        def add_call(duration:)
          increment_counter(CALL_COUNT)
          increment_counter(CALL_DURATION, duration)
        end

        def payload
          return {} if counter_value(CALL_COUNT) == 0

          {
            iam_service_calls: counter_value(CALL_COUNT),
            iam_service_duration_s: counter_duration(CALL_DURATION)
          }
        end
      end
    end
  end
end
