# frozen_string_literal: true

require 'fast_spec_helper'

RSpec.describe Gitlab::Duo::RiskAssessment::PayloadCodec, feature_category: :dap_code_review do
  describe '.encode' do
    it 'returns compressed JSON that .decode reads back' do
      value = [[0, 2, 3, 'Adds a column.'], [1, nil, 4, 'No answer.']]

      encoded = described_class.encode(value)

      expect(encoded.encoding).to eq(Encoding::BINARY)
      expect(described_class.decode(encoded)).to eq(value)
    end

    it 'fits 300 results with reasons that compress worse than the real ones', :aggregate_failures do
      random = Random.new(1)
      words = Array.new(2000) { Array.new(random.rand(3..10)) { ('a'..'z').to_a.sample(random: random) }.join }
      reason = -> { Array.new(120) { words.sample(random: random) }.join(' ').byteslice(0, 500) }
      results = Array.new(300) { |index| [index, 4, 4, reason.call] }

      encoded_bytes = described_class.encode(results).bytesize

      expect(Gitlab::Json.dump(results).bytesize.fdiv(encoded_bytes)).to be < 2.94
      expect(encoded_bytes).to be < described_class::MAX_ENCODED_BYTES
    end
  end

  describe '.decode' do
    it 'returns a value that cannot be changed in place', :aggregate_failures do
      decoded = described_class.decode(described_class.encode([[0, 2, 3, 'reason'], { 'key' => ['value'] }]))

      expect(decoded).to be_frozen
      expect(decoded.first).to be_frozen
      expect(decoded.first.last).to be_frozen
      expect(decoded.last['key'].first).to be_frozen
    end

    it 'raises for data that is not compressed' do
      expect { described_class.decode('[]') }.to raise_error(described_class::DecodeError)
    end

    it 'raises for compressed data that is not JSON' do
      data = Zlib::Deflate.deflate('not json')

      expect { described_class.decode(data) }.to raise_error(described_class::DecodeError)
    end

    it 'raises for a compressed stream that is cut short' do
      data = described_class.encode([[0, 2, 3, 'reason']])

      expect { described_class.decode(data.byteslice(0, data.bytesize - 4)) }
        .to raise_error(described_class::DecodeError, 'payload is truncated')
    end

    it 'raises for data after the end of the compressed stream' do
      data = described_class.encode([[0, 2, 3, 'reason']])

      expect { described_class.decode("#{data}extra") }
        .to raise_error(described_class::DecodeError, 'payload has trailing data')
    end

    it 'raises when the data inflates past the limit' do
      data = Zlib::Deflate.deflate(Gitlab::Json.dump(['a' * described_class::MAX_DECODED_BYTES]))

      expect { described_class.decode(data) }.to raise_error(described_class::DecodeError, 'payload is too large')
    end
  end
end
