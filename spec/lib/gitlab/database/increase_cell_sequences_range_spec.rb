# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::Database::IncreaseCellSequencesRange, :silence_stdout, feature_category: :cell do
  describe '#execute' do
    subject(:execute) { described_class.new(sequence_names).execute }

    let(:connection) { ApplicationRecord.connection }
    let(:sequence_names) do
      %w[
        test_sequence_range_0_90000 test_sequence_range_300000_390000 test_sequence_range_700000_790000
        test_sequence_range_unused
      ]
    end

    let(:sequence_ranges) do
      [
        Gitlab::Cells::TopologyService::SequenceRange.new(minval: 1, maxval: 100000),
        Gitlab::Cells::TopologyService::SequenceRange.new(minval: 300000, maxval: 399999),
        Gitlab::Cells::TopologyService::SequenceRange.new(minval: 600000, maxval: 699999)
      ]
    end

    let(:cell_service) do
      instance_double(Gitlab::TopologyServiceClient::CellService, cell_sequence_ranges: sequence_ranges)
    end

    before do
      allow(Gitlab::TopologyServiceClient::CellService).to receive(:new).and_return(cell_service)

      acsr = Gitlab::Database::AlterCellSequencesRange.new(1, 100000, connection)

      connection.execute(acsr.alter_new_sequences_range_function)
      connection.execute(acsr.alter_new_sequences_range_trigger)

      connection.execute(<<~SQL)
        CREATE SEQUENCE test_sequence_range_0_90000 START 1 MINVALUE 1 MAXVALUE 90000;
        CREATE SEQUENCE test_sequence_range_300000_390000 START 300000 MINVALUE 300000 MAXVALUE 390000;
        CREATE SEQUENCE test_sequence_range_700000_790000 START 700000 MINVALUE 700000 MAXVALUE 790000;
        CREATE SEQUENCE test_sequence_range_unused START 800000 MINVALUE 800000 MAXVALUE 890000;

        SELECT nextval('test_sequence_range_0_90000');
        SELECT nextval('test_sequence_range_300000_390000');
        SELECT nextval('test_sequence_range_700000_790000');
      SQL
    end

    after do
      connection.execute(<<~SQL)
        DROP EVENT TRIGGER IF EXISTS alter_new_sequences_range;
        DROP FUNCTION IF EXISTS alter_new_sequences_range;
      SQL
    end

    context 'without sequence ranges' do
      let(:sequence_ranges) { nil }

      it 'does not alter any sequence' do
        expect(Gitlab::Database::AlterCellSequencesRange).not_to receive(:new)

        execute
      end
    end

    context 'with sequence ranges' do
      it 'skips databases that share the connection of another database' do
        expect(Gitlab::Database::EachDatabase).to receive(:each_connection)
          .with(include_shared: false).twice.and_call_original

        execute
      end

      it 'updates the given sequences minval, maxval with the smallest possible range', :aggregate_failures do
        allow(Gitlab::AppLogger).to receive(:info).and_call_original

        expect(Gitlab::AppLogger).to receive(:info).with(hash_including(
          Labkit::Fields::CLASS_NAME => described_class.name,
          'message' => 'No additional sequence range could be found for the sequence',
          Labkit::Fields::ADDITIONAL_DETAILS => 'sequence_name: test_sequence_range_700000_790000'
        ))
        expect(cell_service).not_to receive(:claim_sequence_range)

        expect { execute }.to output(a_string_including(
          'main: moved test_sequence_range_0_90000 to 300000..399999',
          'main: no next sequence range for test_sequence_range_700000_790000, left in its range'
        )).to_stdout

        sequence_0 = Gitlab::Database::PostgresSequence.find_by(seq_name: 'test_sequence_range_0_90000')
        expect(sequence_0.seq_min).to eq(sequence_ranges[1].minval)
        expect(sequence_0.seq_max).to eq(sequence_ranges[1].maxval)

        sequence_300000 = Gitlab::Database::PostgresSequence.find_by(seq_name: 'test_sequence_range_300000_390000')
        expect(sequence_300000.seq_min).to eq(sequence_ranges[2].minval)
        expect(sequence_300000.seq_max).to eq(sequence_ranges[2].maxval)
      end

      context 'when a sequence without a next range has less than half of its range left' do
        let(:claimed_range) { Gitlab::Cells::TopologyService::SequenceRange.new(minval: 790001, maxval: 890000) }
        let(:claim_response) do
          Gitlab::Cells::TopologyService::ClaimSequenceRangeResponse.new(
            range: claimed_range,
            sequence_ranges: [*sequence_ranges, claimed_range]
          )
        end

        let(:saturating_sequence) do
          Gitlab::Database::PostgresSequence.find_by(seq_name: 'test_sequence_range_700000_790000')
        end

        before do
          # 45_000 of the 90_001 values in 700000..790000 are left
          connection.execute("SELECT setval('test_sequence_range_700000_790000', 745000)")
        end

        it 'claims one range after the highest known maxval and moves the sequence into it', :aggregate_failures do
          expect(cell_service).to receive(:claim_sequence_range).with(after_maxval: 699999).once
            .and_return(claim_response)

          expect { execute }.to output(a_string_including(
            'Sequence range from the Topology Service: 790001..890000',
            'main: moved test_sequence_range_700000_790000 to 790001..890000'
          )).to_stdout

          expect(saturating_sequence.seq_min).to eq(claimed_range.minval)
          expect(saturating_sequence.seq_max).to eq(claimed_range.maxval)

          sequence_0 = Gitlab::Database::PostgresSequence.find_by(seq_name: 'test_sequence_range_0_90000')
          expect(sequence_0.seq_min).to eq(sequence_ranges[1].minval)
        end

        it 'moves a sequence with fewer than 10_000 values left to a claimed range right after its range' do
          connection.execute("SELECT setval('test_sequence_range_700000_790000', 785000)")
          allow(cell_service).to receive(:claim_sequence_range).and_return(claim_response)

          execute

          expect(saturating_sequence.seq_min).to eq(claimed_range.minval)
        end

        context 'when the instance has no cell store' do
          before do
            allow(cell_service).to receive(:claim_sequence_range).and_raise(GRPC::Unimplemented.new('no cell store'))
          end

          it 'raises with the next step before it alters any sequence' do
            expect(Gitlab::Database::AlterCellSequencesRange).not_to receive(:new)

            expect { execute }.to raise_error(RuntimeError, /\(Unimplemented: no cell store\).*add a range there/)
          end
        end

        context 'when the ranges of the cell are in the Topology Service configuration' do
          before do
            allow(cell_service).to receive(:claim_sequence_range)
              .and_raise(GRPC::FailedPrecondition.new('cell has its sequence ranges in config'))
          end

          it 'raises with the next step before it alters any sequence' do
            expect(Gitlab::Database::AlterCellSequencesRange).not_to receive(:new)

            expect { execute }.to raise_error(
              RuntimeError,
              /\(FailedPrecondition: cell has its sequence ranges in config\).*add a range there/
            )
          end
        end

        context 'when the claim fails' do
          before do
            allow(cell_service).to receive(:claim_sequence_range)
              .and_raise(GRPC::DeadlineExceeded.new('claim timed out'))
          end

          it 'raises before it alters any sequence' do
            expect(Gitlab::Database::AlterCellSequencesRange).not_to receive(:new)

            expect { execute }.to raise_error(
              RuntimeError,
              /\(DeadlineExceeded: claim timed out\)\. No sequence was changed\. Running the task again is safe\./
            )
          end
        end
      end

      context 'when a sequence without a next range has half or more of its range left' do
        before do
          # 45_001 of the 90_001 values in 700000..790000 are left
          connection.execute("SELECT setval('test_sequence_range_700000_790000', 744999)")
        end

        it 'does not claim a range', :aggregate_failures do
          expect(cell_service).not_to receive(:claim_sequence_range)

          execute

          expect(Gitlab::Database::PostgresSequence.find_by(seq_name: 'test_sequence_range_700000_790000').seq_max)
            .to eq(790000)
        end
      end
    end
  end
end
