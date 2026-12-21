# frozen_string_literal: true

require 'fast_spec_helper'

RSpec.describe Gitlab::Config::Entry::Unspecified, feature_category: :pipeline_composition do
  let(:unspecified) { described_class.new(entry) }
  let(:entry) { instance_double(Gitlab::Config::Entry::Node) }

  describe '#valid?' do
    it 'delegates method to entry' do
      allow(entry).to receive(:valid?).and_return(:valid)

      expect(unspecified.valid?).to eq :valid
    end
  end

  describe '#errors' do
    it 'delegates method to entry' do
      allow(entry).to receive(:errors).and_return(:errors)

      expect(unspecified.errors).to eq :errors
    end
  end

  describe '#value' do
    it 'delegates method to entry' do
      allow(entry).to receive(:value).and_return(:value)

      expect(unspecified.value).to eq :value
    end
  end

  describe '#specified?' do
    it 'is always false' do
      allow(entry).to receive(:specified?).and_return(true)

      expect(unspecified.specified?).to be false
    end
  end
end
