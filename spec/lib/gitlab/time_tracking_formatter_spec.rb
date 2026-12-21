# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::TimeTrackingFormatter, feature_category: :team_planning do
  describe '#parse' do
    let(:keep_zero) { false }

    subject(:parsed_duration) { described_class.parse(duration_string, keep_zero: keep_zero) }

    context 'for positive durations' do
      let(:duration_string) { '3h 20m' }

      it { expect(parsed_duration).to eq(12_000) }
    end

    context 'for negative durations' do
      let(:duration_string) { '-3h 20m' }

      it { expect(parsed_duration).to eq(-12_000) }
    end

    context 'for durations with months' do
      let(:duration_string) { '1mo' }

      it 'uses our custom conversions' do
        expect(parsed_duration).to eq(576_000)
      end
    end

    context 'when the duration is nil' do
      let(:duration_string) { nil }

      it 'returns nil' do
        expect(parsed_duration).to be_nil
      end
    end

    context 'when the duration is zero' do
      let(:duration_string) { '0h' }

      context 'when keep_zero is false' do
        it 'returns nil' do
          expect(parsed_duration).to be_nil
        end
      end

      context 'when keep_zero is true' do
        let(:keep_zero) { true }

        it 'returns zero' do
          expect(parsed_duration).to eq(0)
        end
      end
    end
  end

  describe '#output' do
    let(:num_seconds) { 178_800 }

    subject(:formatted_output) { described_class.output(num_seconds) }

    context 'when time_tracking_limit_to_hours setting is true' do
      before do
        stub_application_setting(time_tracking_limit_to_hours: true)
      end

      it { expect(formatted_output).to eq('49h 40m') }
    end

    context 'when time_tracking_limit_to_hours setting is false' do
      before do
        stub_application_setting(time_tracking_limit_to_hours: false)
      end

      it { expect(formatted_output).to eq('1w 1d 1h 40m') }
    end

    context 'with negative time input' do
      let(:num_seconds) { -178_800 }

      it { expect(formatted_output).to eq('-1w 1d 1h 40m') }
    end
  end
end
