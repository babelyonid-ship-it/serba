# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Mcp::Tools::Observability::TimeWindow, feature_category: :observability do
  using RSpec::Parameterized::TableSyntax

  let(:now) { Time.utc(2026, 12, 9, 12, 0, 0) }
  let(:max_duration) { 7.days }

  before do
    travel_to(now)
  end

  def parse(start_value, end_value)
    described_class.parse(start_value, end_value, max_duration: max_duration)
  end

  describe '.parse' do
    where(:start_value, :end_value, :start_time, :end_time) do
      nil                         | nil                      | '2026-12-09T11:00:00Z' | '2026-12-09T12:00:00Z'
      '30m'                       | nil                      | '2026-12-09T11:30:00Z' | '2026-12-09T12:00:00Z'
      '2h'                        | nil                      | '2026-12-09T10:00:00Z' | '2026-12-09T12:00:00Z'
      '7d'                        | nil                      | '2026-12-02T12:00:00Z' | '2026-12-09T12:00:00Z'
      nil                         | '2026-12-09T10:00:00Z'   | '2026-12-09T09:00:00Z' | '2026-12-09T10:00:00Z'
      '2026-12-09T09:00:00Z'      | nil                      | '2026-12-09T09:00:00Z' | '2026-12-09T12:00:00Z'
      '2026-12-09T09:00:00.9Z'    | '2026-12-09T10:00:00.5Z' | '2026-12-09T09:00:00Z' | '2026-12-09T10:00:00Z'
      '2026-12-09T11:00:00+02:00' | '2026-12-09T10:00:00Z'   | '2026-12-09T09:00:00Z' | '2026-12-09T10:00:00Z'
      '1h'                        | '2026-12-10T12:00:00Z'   | '2026-12-09T11:00:00Z' | '2026-12-10T12:00:00Z'
    end

    with_them do
      it 'returns the window in UTC, floored to whole seconds', :aggregate_failures do
        window = parse(start_value, end_value)

        expect(window.to_h).to eq(start: start_time, end: end_time)
        expect(window.start_time.usec).to eq(0)
        expect(window.end_time.usec).to eq(0)
      end
    end

    where(:start_value, :end_value, :message) do
      'yesterday'              | nil                    | 'start must be an RFC 3339 time'
      '1w'                     | nil                    | 'start must be an RFC 3339 time'
      '2026-12-09T11:00:00'    | nil                    | 'start must be an RFC 3339 time'
      '2026-12-09'             | nil                    | 'start must be an RFC 3339 time'
      nil                      | '1h'                   | 'end must be an RFC 3339 time'
      nil                      | '2026-12-09T11:00:00'  | 'end must be an RFC 3339 time'
      '2026-12-09T12:00:00Z'   | '2026-12-09T12:00:00Z' | 'start must be before end'
      '1h'                     | '2026-12-09T10:00:00Z' | 'start must be before end'
      '8d'                     | nil                    | 'start must be at most 7 days before end'
    end

    with_them do
      it 'raises an ArgumentError' do
        expect { parse(start_value, end_value) }.to raise_error(ArgumentError, a_string_starting_with(message))
      end
    end

    it 'offers a duration only in the start error', :aggregate_failures do
      expect { parse('soon', nil) }.to raise_error(ArgumentError,
        'start must be an RFC 3339 time, for example 2026-01-02T15:04:05Z, or a duration such as 1h')
      expect { parse(nil, 'soon') }.to raise_error(ArgumentError,
        'end must be an RFC 3339 time, for example 2026-01-02T15:04:05Z')
    end

    it 'accepts a window of exactly the maximum duration' do
      expect(parse('7d', nil).duration).to eq(7.days.to_i)
    end
  end

  describe 'conversions' do
    subject(:window) { parse('2026-12-09T11:00:00Z', '2026-12-09T12:00:00Z') }

    it 'returns the duration in seconds, the bounds in milliseconds, and RFC 3339 times', :aggregate_failures do
      expect(window.duration).to eq(3600)
      expect(window.start_ms).to eq((now.to_i - 3600) * 1000)
      expect(window.end_ms).to eq(now.to_i * 1000)
      expect(window.to_h).to eq(start: '2026-12-09T11:00:00Z', end: '2026-12-09T12:00:00Z')
    end
  end
end
