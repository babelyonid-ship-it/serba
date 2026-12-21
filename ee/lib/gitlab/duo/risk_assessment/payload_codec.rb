# frozen_string_literal: true

module Gitlab
  module Duo
    module RiskAssessment
      module PayloadCodec
        MAX_ENCODED_BYTES = 64.kilobytes
        # Compressed data can inflate to about 1000 times its size, so decoding stops at this limit.
        MAX_DECODED_BYTES = 256.kilobytes

        DecodeError = Class.new(StandardError)

        def self.encode(value)
          Zlib::Deflate.deflate(::Gitlab::Json.dump(value))
        end

        def self.decode(data)
          deep_freeze(::Gitlab::Json::SafeParser.parse(inflate(data)))
        rescue Zlib::Error, JSON::ParserError => e
          raise DecodeError, e.message
        end

        def self.deep_freeze(value)
          case value
          when Array
            value.each { |item| deep_freeze(item) }
          when Hash
            value.each_value { |item| deep_freeze(item) }
          end

          value.freeze
        end
        private_class_method :deep_freeze

        def self.inflate(data)
          inflater = Zlib::Inflate.new
          json = +''

          inflater.inflate(data) do |chunk|
            json << chunk

            raise DecodeError, 'payload is too large' if json.bytesize > MAX_DECODED_BYTES
          end
          raise DecodeError, 'payload is truncated' unless inflater.finished?
          raise DecodeError, 'payload has trailing data' unless inflater.total_in == data.bytesize

          json
        ensure
          inflater.close
        end
        private_class_method :inflate
      end
    end
  end
end
