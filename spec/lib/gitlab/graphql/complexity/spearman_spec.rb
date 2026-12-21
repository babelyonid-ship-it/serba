# frozen_string_literal: true

require 'fast_spec_helper'

RSpec.describe Gitlab::Graphql::Complexity::Spearman, feature_category: :api do
  let(:xs) { [1, 2, 2, 3, 5] }
  let(:ys) { [10, 30, 20, 40, 50] }
  let(:weights) { [1, 3, 1, 2, 1] }

  describe '.midranks' do
    it 'gives tied values their average rank' do
      expect(described_class.midranks(xs, [1] * 5)).to eq([1.0, 2.5, 2.5, 4.0, 5.0])
    end

    it 'counts each value as many times as its weight' do
      expect(described_class.midranks(xs, weights)).to eq([1.0, 3.5, 3.5, 6.5, 8.0])
    end
  end

  describe '.correlation' do
    # Expected values come from the reference implementation (stats.go in
    # gitlab-org/quality/api-platform/graphql-complexity-metric).
    it 'correlates ranks with ties', :aggregate_failures do
      expect(described_class.correlation(xs, ys)).to be_within(1e-12).of(0.9746794344808964)
      expect(described_class.correlation(xs, ys, weights)).to be_within(1e-12).of(0.9612755239323388)
    end

    it 'is -1 for reversed ranks' do
      expect(described_class.correlation([1, 2, 3], [3, 2, 1])).to eq(-1.0)
    end

    it 'is NaN when one side has no spread' do
      expect(described_class.correlation([1, 1, 1], [1, 2, 3])).to be_nan
    end
  end
end
