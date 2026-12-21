# frozen_string_literal: true

require 'fast_spec_helper'

RSpec.describe Gitlab::Graphql::WindowedArray, feature_category: :api do
  describe '#precomputed_total_count' do
    it 'returns the total without loading any items' do
      loader = ->(_offset, _limit) { raise 'loaded' }

      expect(described_class.new(7, loader).precomputed_total_count).to eq(7)
    end
  end
end
