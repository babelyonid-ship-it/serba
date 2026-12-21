# frozen_string_literal: true

require 'fast_spec_helper'

RSpec.describe Gitlab::Chaos, feature_category: :tooling do
  describe '.leak_mem' do
    it 'sleeps for the remaining duration after retaining memory' do
      expect(Kernel).to receive(:sleep) do |duration|
        expect(duration).to be_between(0, 30)
      end

      described_class.leak_mem(1, 30)
    end

    it 'does not sleep for a negative duration' do
      expect(Kernel).to receive(:sleep).with(0)

      described_class.leak_mem(1, -1)
    end
  end
end
