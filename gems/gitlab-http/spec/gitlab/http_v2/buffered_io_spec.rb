# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::HTTP_V2::BufferedIo do
  describe '#readuntil' do
    let(:mock_io) { StringIO.new('a') }
    let(:start_time) { Process.clock_gettime(Process::CLOCK_MONOTONIC) }

    before do
      stub_const('Gitlab::HTTP_V2::BufferedIo::HEADER_READ_TIMEOUT', 0.1)
    end

    subject(:readuntil) do
      described_class.new(mock_io).readuntil('a', false, start_time)
    end

    it 'does not raise a timeout error' do
      expect { readuntil }.not_to raise_error
    end

    context 'when the response contains infinitely long headers' do
      before do
        stub_const("#{described_class}::MAX_HEADER_LINE_BYTES", 10 * 1024 * 1024)

        read_counter = 0

        allow(mock_io).to receive(:read_nonblock) do |buffer_size, *_|
          read_counter += 1
          raise 'Test did not raise HeaderReadTimeout' if read_counter > 10

          sleep 0.01
          'H' * buffer_size
        end
      end

      it 'raises a timeout error' do
        expect do
          readuntil
        end.to raise_error(Gitlab::HTTP_V2::HeaderReadTimeout,
          /Request timed out after reading headers for 0\.[0-9]+ seconds/)
      end

      context 'when not passing start_time' do
        subject(:readuntil) do
          described_class.new(mock_io).readuntil('a', false)
        end

        it 'raises a timeout error' do
          expect do
            readuntil
          end.to raise_error(Gitlab::HTTP_V2::HeaderReadTimeout,
            /Request timed out after reading headers for 0\.[0-9]+ seconds/)
        end
      end
    end

    context 'when a line has no terminator' do
      before do
        stub_const("#{described_class}::HEADER_READ_TIMEOUT", 60)
        stub_const("#{described_class}::MAX_HEADER_LINE_BYTES", 1024)

        read_counter = 0

        allow(mock_io).to receive(:read_nonblock) do
          read_counter += 1
          raise 'Test did not raise ResponseHeadersTooLarge' if read_counter > 10

          'H' * 512
        end
      end

      it 'raises an error once the line passes the size limit' do
        expect { readuntil }.to raise_error(Gitlab::HTTP_V2::ResponseHeadersTooLarge,
          'Response header line is larger than 1024 bytes')
      end
    end

    context 'when a line is within the size limit' do
      let(:mock_io) { StringIO.new("#{'H' * 512}a") }

      before do
        stub_const("#{described_class}::MAX_HEADER_LINE_BYTES", 1024)
      end

      it 'returns the line' do
        expect(readuntil).to eq("#{'H' * 512}a")
      end
    end

    context 'when a line over the size limit arrives in a single read' do
      let(:mock_io) { StringIO.new("#{'H' * 2048}a") }

      before do
        stub_const("#{described_class}::MAX_HEADER_LINE_BYTES", 1024)
      end

      it 'raises an error' do
        expect { readuntil }.to raise_error(Gitlab::HTTP_V2::ResponseHeadersTooLarge,
          'Response header line is larger than 1024 bytes')
      end
    end

    context 'when reading several lines from the same socket' do
      let(:line) { "#{'H' * 99}\n" }
      let(:socket) { described_class.new(mock_io) }

      before do
        stub_const("#{described_class}::MAX_HEADERS_BYTES", 1024)
      end

      def read_lines(count)
        count.times { socket.readuntil("\n") }
      end

      context 'when the lines pass the total size limit' do
        let(:mock_io) { StringIO.new(line * 20) }

        it 'raises an error' do
          expect { read_lines(10) }.not_to raise_error
          expect { read_lines(1) }.to raise_error(Gitlab::HTTP_V2::ResponseHeadersTooLarge,
            'Response headers are larger than 1024 bytes')
        end
      end

      context 'when a body is read between the lines' do
        let(:mock_io) { StringIO.new("#{line * 10}#{'B' * 1000}#{line * 10}") }

        it 'does not count the lines read before the body' do
          read_lines(10)
          socket.read(1000)

          expect { read_lines(10) }.not_to raise_error
        end
      end

      context 'when the body read is smaller than the lines before it' do
        let(:mock_io) { StringIO.new("#{line * 10}B#{line * 10}") }

        it 'keeps counting the lines read before the body' do
          read_lines(10)
          socket.read(1)

          expect { read_lines(10) }.to raise_error(Gitlab::HTTP_V2::ResponseHeadersTooLarge)
        end
      end

      context 'when a request is written between the lines' do
        let(:mock_io) { StringIO.new(line * 20) }

        it 'starts counting again' do
          read_lines(10)
          allow(mock_io).to receive(:write_nonblock) { |str, *| str.bytesize }
          socket.write('GET / HTTP/1.1')

          expect { read_lines(10) }.not_to raise_error
        end
      end
    end
  end
end
