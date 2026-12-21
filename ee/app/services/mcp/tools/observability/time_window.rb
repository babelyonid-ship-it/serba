# frozen_string_literal: true

module Mcp
  module Tools
    module Observability
      class TimeWindow
        RELATIVE_FORMAT = /\A(\d+)([mhd])\z/
        UTC_OFFSET_FORMAT = /(?:Z|[+-]\d{2}:\d{2})\z/i
        UNITS = { 'm' => 1.minute, 'h' => 1.hour, 'd' => 1.day }.freeze
        LOOKBACK = 1.hour

        attr_reader :start_time, :end_time

        def self.parse(start_value, end_value, max_duration:)
          now = Time.current.utc.floor
          end_time = end_value.present? ? parse_time(end_value, :end) : now
          start_time = start_value.present? ? parse_start(start_value, now) : end_time - LOOKBACK

          raise ArgumentError, 'start must be before end' unless start_time < end_time

          if end_time - start_time > max_duration
            raise ArgumentError, "start must be at most #{max_duration.inspect} before end"
          end

          new(start_time, end_time)
        end

        def initialize(start_time, end_time)
          @start_time = start_time
          @end_time = end_time
        end

        def duration
          (end_time - start_time).to_i
        end

        def start_ms
          start_time.to_i * 1000
        end

        def end_ms
          end_time.to_i * 1000
        end

        def to_h
          { start: start_time.iso8601, end: end_time.iso8601 }
        end

        def self.parse_start(value, now)
          match = RELATIVE_FORMAT.match(value.to_s)
          return parse_time(value, :start) unless match

          now - (match[1].to_i * UNITS.fetch(match[2]))
        end
        private_class_method :parse_start

        # @note Time.iso8601 reads a time with no offset in the server's timezone, so require one.
        def self.parse_time(value, name)
          raise ArgumentError unless UTC_OFFSET_FORMAT.match?(value.to_s)

          Time.iso8601(value.to_s).utc.floor
        rescue ArgumentError
          message = "#{name} must be an RFC 3339 time, for example 2026-01-02T15:04:05Z"
          message += ', or a duration such as 1h' if name == :start
          raise ArgumentError, message
        end
        private_class_method :parse_time
      end
    end
  end
end
