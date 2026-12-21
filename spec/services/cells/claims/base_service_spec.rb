# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Cells::Claims::BaseService, feature_category: :cell do
  # BaseService methods are private; use a minimal test subclass to exercise them.
  let(:test_service_class) do
    Class.new(described_class) do
      public :chunk_records, :estimate_record_size
    end
  end

  let(:service) { test_service_class.new }

  describe '#chunk_records' do
    subject(:chunks) { service.chunk_records(creates, destroys) }

    let(:size_by_claim_value) { { 's' => 100, 'b' => 500, 'j' => 501, 'l' => 600, 'o' => 2000 } }

    def record(source_id, value = 's')
      {
        claim: { route: value },
        subject: { type: :user, id: source_id },
        source: { type: :rails_table_routes, rails_primary_key_id: source_id }
      }
    end

    before do
      stub_const("Cells::Claims::BaseService::MAX_GRPC_MESSAGE_BYTES", 1000)

      allow(service).to receive(:estimate_record_size) { |r| size_by_claim_value.fetch(r[:claim][:route]) }
    end

    context 'when both creates and destroys are empty' do
      let(:creates) { [] }
      let(:destroys) { [] }

      it 'returns an empty array' do
        expect(chunks).to eq([])
      end
    end

    context 'when all records fit within the limit' do
      let(:creates) { [record(1), record(2)] }
      let(:destroys) { [record(3)] }

      it 'returns a single chunk' do
        expect(chunks).to eq([[[record(1), record(2)], [record(3)]]])
      end
    end

    context 'when creates exceed the limit' do
      let(:creates) { [record(1, 'l'), record(2, 'l')] }
      let(:destroys) { [] }

      it 'splits into multiple chunks' do
        expect(chunks).to eq([
          [[record(1, 'l')], []],
          [[record(2, 'l')], []]
        ])
      end
    end

    context 'when destroys exceed the limit' do
      let(:creates) { [] }
      let(:destroys) { [record(1, 'l'), record(2, 'l')] }

      it 'splits into multiple chunks' do
        expect(chunks).to eq([
          [[], [record(1, 'l')]],
          [[], [record(2, 'l')]]
        ])
      end
    end

    context 'when combined creates and destroys of different source records exceed the limit' do
      let(:creates) { [record(1, 'l')] }
      let(:destroys) { [record(2, 'l')] }

      it 'puts the destroys in the first chunk' do
        expect(chunks).to eq([
          [[], [record(2, 'l')]],
          [[record(1, 'l')], []]
        ])
      end
    end

    context 'when a single record exceeds the limit' do
      let(:creates) { [record(1, 'o')] }
      let(:destroys) { [] }

      it 'keeps the record in its own chunk' do
        expect(chunks).to eq([[[record(1, 'o')], []]])
      end
    end

    context 'when small records follow a large record' do
      let(:creates) { [record(1, 'l'), record(2, 'l'), record(3)] }
      let(:destroys) { [] }

      it 'groups small records with the next large record' do
        expect(chunks).to eq([
          [[record(1, 'l')], []],
          [[record(2, 'l'), record(3)], []]
        ])
      end
    end

    context 'when record count exceeds MAX_RECORDS_PER_CHUNK' do
      let(:creates) { [record(1), record(2), record(3)] }
      let(:destroys) { [] }

      before do
        stub_const("Cells::Claims::BaseService::MAX_RECORDS_PER_CHUNK", 2)
      end

      it 'splits into multiple chunks based on record count' do
        expect(chunks).to eq([
          [[record(1), record(2)], []],
          [[record(3)], []]
        ])
      end
    end

    context 'when record count exceeds MAX_RECORDS_PER_CHUNK across creates and destroys' do
      let(:creates) { [record(1)] }
      let(:destroys) { [record(2), record(3), record(4)] }

      before do
        stub_const("Cells::Claims::BaseService::MAX_RECORDS_PER_CHUNK", 2)
      end

      it 'splits across both creates and destroys respecting the record cap' do
        expect(chunks).to eq([
          [[], [record(2), record(3)]],
          [[record(1)], [record(4)]]
        ])
      end
    end

    context 'when total size is exactly at MAX_GRPC_MESSAGE_BYTES' do
      let(:creates) { [record(1, 'b'), record(2, 'b')] }
      let(:destroys) { [] }

      it 'fits into a single chunk' do
        expect(chunks).to eq([[[record(1, 'b'), record(2, 'b')], []]])
      end
    end

    context 'when total size is one byte over MAX_GRPC_MESSAGE_BYTES' do
      let(:creates) { [record(1, 'j'), record(2, 'j')] }
      let(:destroys) { [] }

      it 'splits into two chunks' do
        expect(chunks).to eq([
          [[record(1, 'j')], []],
          [[record(2, 'j')], []]
        ])
      end
    end

    context 'when record count is exactly at MAX_RECORDS_PER_CHUNK' do
      let(:creates) { [record(1), record(2), record(3)] }
      let(:destroys) { [] }

      before do
        stub_const("Cells::Claims::BaseService::MAX_RECORDS_PER_CHUNK", 3)
      end

      it 'fits into a single chunk' do
        expect(chunks).to eq([[[record(1), record(2), record(3)], []]])
      end
    end

    context 'when record count is one over MAX_RECORDS_PER_CHUNK' do
      let(:creates) { [record(1), record(2), record(3), record(4)] }
      let(:destroys) { [] }

      before do
        stub_const("Cells::Claims::BaseService::MAX_RECORDS_PER_CHUNK", 3)
      end

      it 'splits into two chunks' do
        expect(chunks).to eq([
          [[record(1), record(2), record(3)], []],
          [[record(4)], []]
        ])
      end
    end

    context 'when source records have both creates and destroys' do
      let(:creates) { [record(1), record(2), record(3)] }
      let(:destroys) { [record(1), record(2), record(3)] }

      context 'and the record count exceeds MAX_RECORDS_PER_CHUNK' do
        before do
          stub_const("Cells::Claims::BaseService::MAX_RECORDS_PER_CHUNK", 3)
        end

        it 'keeps the create and the destroy of each source record in the same chunk' do
          expect(chunks).to eq([
            [[record(1)], [record(1)]],
            [[record(2)], [record(2)]],
            [[record(3)], [record(3)]]
          ])
        end
      end

      context 'and the size exceeds MAX_GRPC_MESSAGE_BYTES' do
        let(:creates) { [record(1, 'b'), record(2, 'b')] }
        let(:destroys) { [record(1, 'b'), record(2, 'b')] }

        it 'keeps the create and the destroy of each source record in the same chunk' do
          expect(chunks).to eq([
            [[record(1, 'b')], [record(1, 'b')]],
            [[record(2, 'b')], [record(2, 'b')]]
          ])
        end
      end

      context 'and a source record exceeds MAX_RECORDS_PER_CHUNK by itself' do
        let(:creates) { [record(1, 's'), record(1, 'b'), record(2)] }
        let(:destroys) { [record(1, 's'), record(1, 'b')] }

        before do
          stub_const("Cells::Claims::BaseService::MAX_GRPC_MESSAGE_BYTES", 10_000)
          stub_const("Cells::Claims::BaseService::MAX_RECORDS_PER_CHUNK", 3)
        end

        it 'keeps the source record in its own chunk' do
          expect(chunks).to eq([
            [[record(1, 's'), record(1, 'b')], [record(1, 's'), record(1, 'b')]],
            [[record(2)], []]
          ])
        end
      end
    end

    context 'when some source records only have destroys' do
      let(:creates) { [record(1), record(3)] }
      let(:destroys) { [record(1), record(2)] }

      before do
        stub_const("Cells::Claims::BaseService::MAX_RECORDS_PER_CHUNK", 2)
      end

      it 'puts them before the source records with creates' do
        expect(chunks).to eq([
          [[], [record(2)]],
          [[record(1)], [record(1)]],
          [[record(3)], []]
        ])
      end
    end
  end

  describe '#estimate_record_size' do
    let(:overhead) { Cells::Claims::BaseService::GRPC_PER_RECORD_OVERHEAD_BYTES }

    it 'adds the claim value bytesize to the fixed overhead' do
      record = { claim: { route: 'abc' }, subject: { type: :user, id: 1 } }

      expect(service.estimate_record_size(record)).to eq('abc'.bytesize + overhead)
    end

    it 'measures multibyte claim values by byte length' do
      record = { claim: { route: 'áé' } }

      expect(service.estimate_record_size(record)).to eq('áé'.bytesize + overhead)
    end

    it 'falls back to the overhead when the claim is missing' do
      expect(service.estimate_record_size({ subject: { type: :user, id: 1 } })).to eq(overhead)
    end
  end
end
