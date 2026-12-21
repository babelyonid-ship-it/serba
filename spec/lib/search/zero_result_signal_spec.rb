# frozen_string_literal: true

require 'fast_spec_helper'

RSpec.describe Search::ZeroResultSignal, feature_category: :global_search do
  describe '.properties' do
    it 'flags an empty result set' do
      expect(described_class.properties([])).to eq({ zero_result: 1 })
    end

    it 'flags a populated result set' do
      expect(described_class.properties([:a_result])).to eq({ zero_result: 0 })
    end

    it 'treats a nil result set as empty' do
      expect(described_class.properties(nil)).to eq({ zero_result: 1 })
    end

    context 'with a page argument' do
      it 'emits the signal on the first page' do
        expect(described_class.properties([], page: 1)).to eq({ zero_result: 1 })
      end

      it 'emits the signal when the page is absent or unparseable' do
        expect(described_class.properties([], page: nil)).to eq({ zero_result: 1 })
        expect(described_class.properties([], page: 'not-a-page')).to eq({ zero_result: 1 })
      end

      # An empty page 2 means the result set ran out, which is not a zero-result search.
      it 'omits the signal past the first page' do
        expect(described_class.properties([], page: 2)).to eq({})
        expect(described_class.properties([], page: '7')).to eq({})
      end
    end

    context 'with abuse_detected' do
      # No search ran, so an empty result here means "blocked", not "zero results".
      it 'omits the signal regardless of the result set' do
        expect(described_class.properties([], abuse_detected: true)).to eq({})
        expect(described_class.properties([:a_result], abuse_detected: true)).to eq({})
      end

      it 'emits the signal when abuse is not detected' do
        expect(described_class.properties([], abuse_detected: false)).to eq({ zero_result: 1 })
      end
    end
  end
end
