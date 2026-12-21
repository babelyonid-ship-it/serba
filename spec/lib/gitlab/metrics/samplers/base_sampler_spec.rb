# frozen_string_literal: true

require 'fast_spec_helper'

RSpec.describe Gitlab::Metrics::Samplers::BaseSampler, feature_category: :observability do
  describe '#sleep_interval' do
    subject(:sampler) { described_class.new(interval: interval, logger: instance_double(Logger)) }

    let(:interval) { 10 }

    it 'adds a random step to the interval' do
      expect(sampler.sleep_interval).to be_between(interval * 0.5, interval * 1.5)
    end

    it 'does not use the same step twice in a row' do
      sampler.instance_variable_set(:@interval_steps, [1, 2])

      steps = Array.new(10) { sampler.sleep_interval - interval }

      expect(steps.each_cons(2)).to all(satisfy { |previous, current| previous != current })
    end

    context 'when there are no interval steps' do
      let(:interval) { -1 }

      it { expect(sampler.sleep_interval).to be_nil }
    end
  end
end
