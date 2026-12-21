# frozen_string_literal: true

require 'fast_spec_helper'
require 'labkit/rate_limit'

RSpec.describe Gitlab::RackAttack::RequestThrottleData, feature_category: :rate_limiting do
  let(:throttle_data) do
    described_class.new(
      name: 'throttle_unauthenticated',
      period: 3600,
      limit: 3600,
      observed: 3700,
      now: Time.utc(2021, 1, 5, 10, 29, 30).to_i
    )
  end

  describe '#rounded_limit' do
    it 'normalizes limit to 60-second window' do
      expect(throttle_data.rounded_limit).to eq(60)
    end

    context 'with different periods' do
      it 'rounds up correctly for 120-second period' do
        data = described_class.new(
          name: 'test',
          period: 120,
          limit: 100,
          observed: 0,
          now: Time.now.to_i
        )
        expect(data.rounded_limit).to eq(50)
      end

      it 'rounds up correctly for 15-second period' do
        data = described_class.new(
          name: 'test',
          period: 15,
          limit: 10,
          observed: 0,
          now: Time.now.to_i
        )
        expect(data.rounded_limit).to eq(40)
      end
    end
  end

  describe '#remaining' do
    it 'calculates remaining quota when under limit' do
      data = described_class.new(
        name: 'test',
        period: 60,
        limit: 100,
        observed: 30,
        now: Time.now.to_i
      )
      expect(data.remaining).to eq(70)
    end

    it 'returns 0 when at limit' do
      data = described_class.new(
        name: 'test',
        period: 60,
        limit: 100,
        observed: 100,
        now: Time.now.to_i
      )
      expect(data.remaining).to eq(0)
    end

    it 'returns 0 when over limit' do
      expect(throttle_data.remaining).to eq(0)
    end
  end

  describe '#retry_after' do
    it 'calculates seconds until reset' do
      expect(throttle_data.retry_after).to eq(1830) # 30 minutes 30 seconds
    end

    it 'returns full period at start of window' do
      data = described_class.new(
        name: 'test',
        period: 3600,
        limit: 100,
        observed: 50,
        now: Time.utc(2021, 1, 5, 10, 0, 0).to_i
      )
      expect(data.retry_after).to eq(3600)
    end

    it 'returns 1 second at end of window' do
      data = described_class.new(
        name: 'test',
        period: 3600,
        limit: 100,
        observed: 50,
        now: Time.utc(2021, 1, 5, 10, 59, 59).to_i
      )
      expect(data.retry_after).to eq(1)
    end

    context 'with reset_at' do
      let(:now) { Time.utc(2021, 1, 5, 10, 29, 30) }

      def build(reset_at)
        described_class.new(
          name: 'test', period: 60, limit: 100, observed: 100, now: now.to_i, reset_at: reset_at
        )
      end

      it 'returns the seconds until reset_at when it falls before the next clock boundary' do
        expect(build(now + 15).retry_after).to eq(15)
      end

      it 'returns the seconds until reset_at when it falls after the next clock boundary' do
        expect(build(now + 45).retry_after).to eq(45)
      end

      it 'rounds a fractional remaining time up' do
        expect(build(now + 14.2).retry_after).to eq(15)
      end

      it 'returns at least 1 second when reset_at is now' do
        expect(build(now).retry_after).to eq(1)
      end

      it 'returns at least 1 second when reset_at is already in the past' do
        expect(build(now - 5).retry_after).to eq(1)
      end
    end
  end

  describe '#reset_time' do
    it 'calculates correct reset time' do
      expect(throttle_data.reset_time).to eq(Time.utc(2021, 1, 5, 11, 0, 0))
    end

    context 'with reset_at' do
      let(:now) { Time.utc(2021, 1, 5, 10, 29, 30) }
      let(:reset_at) { Time.utc(2021, 1, 5, 10, 29, 45) }

      let(:data) do
        described_class.new(
          name: 'test', period: 60, limit: 100, observed: 100, now: now.to_i, reset_at: reset_at
        )
      end

      it 'returns reset_at instead of the clock-aligned boundary' do
        expect(data.reset_time).to eq(reset_at)
      end

      it 'stays at now plus retry_after when reset_at has a fractional second' do
        fractional = described_class.new(
          name: 'test', period: 60, limit: 100, observed: 100, now: now.to_i, reset_at: now + 14.2
        )

        expect(fractional.reset_time).to eq(now + fractional.retry_after)
      end
    end
  end

  describe '.from_rack_attack' do
    let(:match_data) do
      {
        discriminator: '127.0.0.1',
        count: 3700,
        period: 1.hour,
        limit: 3600,
        epoch_time: Time.utc(2021, 1, 5, 10, 29, 30).to_i
      }
    end

    it 'creates ThrottleRequestData from Rack::Attack data' do
      data = described_class.from_rack_attack('throttle_unauthenticated', match_data)

      expect(data.name).to eq('throttle_unauthenticated')
      expect(data.period).to eq(3600)
      expect(data.limit).to eq(3600)
      expect(data.observed).to eq(3700)
      expect(data.now).to eq(Time.utc(2021, 1, 5, 10, 29, 30).to_i)
    end

    it 'keeps the clock-aligned reset math because Rack::Attack counters are clock-aligned' do
      data = described_class.from_rack_attack('throttle_unauthenticated', match_data)

      expect(data.reset_at).to be_nil
      expect(data.retry_after).to eq(1830)
      expect(data.reset_time).to eq(Time.utc(2021, 1, 5, 11, 0, 0))
    end

    context 'when name is nil' do
      it 'returns nil and logs a warning' do
        expect(Gitlab::AppLogger).to receive(:warn).with(
          class: 'Gitlab::RackAttack::RequestThrottleData',
          message: '.from_rack_attack called with nil throttle name'
        )

        result = described_class.from_rack_attack(nil, match_data)

        expect(result).to be_nil
      end
    end

    context 'when required keys are missing' do
      it 'returns nil and logs a warning when count is missing' do
        incomplete_data = match_data.except(:count)

        expect(Gitlab::AppLogger).to receive(:warn).with(
          class: 'Gitlab::RackAttack::RequestThrottleData',
          message: /.from_rack_attack called with incomplete data/
        )

        result = described_class.from_rack_attack('throttle_unauthenticated', incomplete_data)

        expect(result).to be_nil
      end

      it 'returns nil and logs a warning when multiple keys are missing' do
        incomplete_data = match_data.except(:count, :limit, :epoch_time)

        expect(Gitlab::AppLogger).to receive(:warn).with(
          class: 'Gitlab::RackAttack::RequestThrottleData',
          message: /.from_rack_attack called with incomplete data/
        )

        result = described_class.from_rack_attack('throttle_unauthenticated', incomplete_data)

        expect(result).to be_nil
      end
    end
  end

  describe '.from_labkit_result' do
    let(:info) do
      instance_double(
        Labkit::RateLimit::Result::Info,
        resolved_limit: 3600,
        resolved_period: 1.hour.to_i,
        count: 3700,
        remaining: 0,
        reset_at: Time.current
      )
    end

    let(:result) { instance_double(Labkit::RateLimit::Result, info: info) }

    it 'creates ThrottleRequestData from a labkit result' do
      data = described_class.from_labkit_result(name: 'throttle_authenticated_api', result: result)

      expect(data.name).to eq('throttle_authenticated_api')
      expect(data.period).to eq(3600)
      expect(data.limit).to eq(3600)
      expect(data.observed).to eq(3700)
    end

    it 'passes labkit reset_at through' do
      data = described_class.from_labkit_result(name: 'throttle_authenticated_api', result: result)

      expect(data.reset_at).to eq(info.reset_at)
    end

    context 'when the counter TTL is reported' do
      let(:now) { Time.utc(2021, 1, 5, 11, 27, 9) }
      let(:reset_at) { now + 51 }

      let(:info) do
        instance_double(
          Labkit::RateLimit::Result::Info,
          resolved_limit: 3600,
          resolved_period: 60,
          count: 3700,
          remaining: 0,
          reset_at: reset_at
        )
      end

      it 'derives Retry-After and the reset headers from the counter TTL' do
        travel_to(now) do
          headers = described_class
            .from_labkit_result(name: 'throttle_authenticated_api', result: result)
            .throttled_response_headers

          expect(headers['Retry-After']).to eq('51')
          expect(headers['RateLimit-Reset']).to eq(reset_at.to_i.to_s)
          expect(headers['RateLimit-ResetTime']).to eq(reset_at.httpdate)
        end
      end
    end

    context 'when the window started after the previous clock boundary' do
      let(:now) { Time.utc(2021, 1, 5, 11, 27, 9) }
      let(:reset_at) { now + 58 }

      let(:info) do
        instance_double(
          Labkit::RateLimit::Result::Info,
          resolved_limit: 3600,
          resolved_period: 60,
          count: 3700,
          remaining: 0,
          reset_at: reset_at
        )
      end

      it 'does not tell the client to retry at the next clock boundary' do
        travel_to(now) do
          labkit = described_class.from_labkit_result(name: 'throttle_authenticated_api', result: result)
          rack_attack = described_class.from_rack_attack(
            'throttle_authenticated_api',
            { count: 3700, period: 60, limit: 3600, epoch_time: now.to_i }
          )

          expect(rack_attack.retry_after).to eq(51)
          expect(labkit.retry_after).to eq(58)
        end
      end
    end

    context 'when conceal_reset is set' do
      let(:now) { Time.utc(2021, 1, 5, 11, 27, 9) }

      def result_for(reset_at)
        instance_double(
          Labkit::RateLimit::Result,
          info: instance_double(
            Labkit::RateLimit::Result::Info,
            resolved_limit: 60, resolved_period: 3600, count: 61, remaining: 0, reset_at: reset_at
          )
        )
      end

      def headers_for(reset_at)
        travel_to(now) do
          described_class
            .from_labkit_result(name: 'shared_name', result: result_for(reset_at), conceal_reset: true)
            .throttled_response_headers
        end
      end

      it 'reports a full period whatever the counter TTL' do
        expect(headers_for(now + 600)).to include(
          'Retry-After' => '3600',
          'RateLimit-Reset' => (now + 3600).to_i.to_s,
          'RateLimit-ResetTime' => (now + 3600).httpdate
        )
      end

      it 'returns the same headers for counters with different reset_at values' do
        expect(headers_for(now + 600)).to eq(headers_for(now + 3300))
      end
    end

    context 'when name is nil' do
      it 'returns nil and logs a warning' do
        expect(Gitlab::AppLogger).to receive(:warn).with(
          class: 'Gitlab::RackAttack::RequestThrottleData',
          message: '.from_labkit_result called with nil throttle name'
        )

        expect(described_class.from_labkit_result(name: nil, result: result)).to be_nil
      end
    end

    context 'when the result has no info' do
      it 'returns nil and logs a warning' do
        expect(Gitlab::AppLogger).to receive(:warn).with(
          class: 'Gitlab::RackAttack::RequestThrottleData',
          message: /\.from_labkit_result called without result info/
        )

        info_less = instance_double(Labkit::RateLimit::Result, info: nil)

        expect(described_class.from_labkit_result(name: 'throttle_authenticated_api', result: info_less)).to be_nil
      end
    end
  end

  describe '#common_response_headers' do
    it 'generates all common headers' do
      headers = throttle_data.common_response_headers

      expect(headers).to eq({
        'RateLimit-Name' => 'throttle_unauthenticated',
        'RateLimit-Limit' => '60',
        'RateLimit-Observed' => '3700',
        'RateLimit-Remaining' => '0',
        'RateLimit-Reset' => '1609844400'
      })
    end

    it 'does not include Retry-After' do
      headers = throttle_data.common_response_headers
      expect(headers).not_to have_key('Retry-After')
    end

    it 'does not include RateLimit-ResetTime' do
      headers = throttle_data.common_response_headers
      expect(headers).not_to have_key('RateLimit-ResetTime')
    end
  end

  describe '#throttled_response_headers' do
    it 'includes all headers including Retry-After' do
      headers = throttle_data.throttled_response_headers

      expect(headers).to eq({
        'RateLimit-Name' => 'throttle_unauthenticated',
        'RateLimit-Limit' => '60',
        'RateLimit-Observed' => '3700',
        'RateLimit-Remaining' => '0',
        'RateLimit-Reset' => '1609844400',
        'RateLimit-ResetTime' => 'Tue, 05 Jan 2021 11:00:00 GMT',
        'Retry-After' => '1830'
      })
    end
  end
end
