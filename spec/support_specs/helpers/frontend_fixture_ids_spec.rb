# frozen_string_literal: true

require 'spec_helper'

RSpec.describe FrontendFixtureIds, feature_category: :tooling do
  describe '.first_id_for' do
    it 'assigns unique non-overlapping blocks below the partition ceiling', :aggregate_failures, if: Gitlab.ee? do
      blocks = described_class.generators.map do |generator|
        first_id = described_class.first_id_for("./#{generator}")
        first_id...(first_id + described_class::BLOCK_SIZE)
      end

      expect(blocks.map(&:begin).uniq.size).to eq(blocks.size)
      blocks.each_cons(2) do |previous, current|
        expect(previous.end).to be <= current.begin
      end
      expect(blocks.last.end).to be <= described_class::MAX_ID
    end

    it 'raises for a file that is not an integration fixture generator' do
      file_path = './ee/spec/frontend/fixtures/unknown_integration.rb'

      expect { described_class.first_id_for(file_path) }
        .to raise_error(ArgumentError, "#{file_path} is not an integration fixture generator")
    end

    context 'when all id blocks are allocated' do
      let(:generator_paths) do
        Array.new(101) { |index| "spec/frontend/fixtures/generator_#{index}_integration.rb" }
      end

      before do
        allow(described_class).to receive(:generators).and_return(generator_paths)
      end

      it 'allows the last available block and rejects the next generator', :aggregate_failures do
        last_first_id = described_class.first_id_for(generator_paths[99])
        expect(last_first_id + described_class::BLOCK_SIZE).to eq(described_class::MAX_ID)

        expect { described_class.first_id_for(generator_paths[100]) }
          .to raise_error(ArgumentError, 'No id block left for another integration fixture generator')
      end
    end
  end

  describe '.reserve! and .restore!' do
    let(:connection) { ApplicationRecord.connection }
    let(:called_sequence) { 'frontend_fixture_ids_called_test' }
    let(:uncalled_sequence) { 'frontend_fixture_ids_uncalled_test' }

    before do
      connection.execute("DROP SEQUENCE IF EXISTS public.#{called_sequence}, public.#{uncalled_sequence}")
      connection.execute("CREATE SEQUENCE public.#{called_sequence} MAXVALUE #{described_class::MAX_ID}")
      connection.execute("SELECT setval('public.#{called_sequence}', 123)")
      connection.execute("CREATE SEQUENCE public.#{uncalled_sequence} MAXVALUE #{described_class::MAX_ID}")
    end

    after do
      connection.execute("DROP SEQUENCE IF EXISTS public.#{called_sequence}, public.#{uncalled_sequence}")
    end

    it 'reserves ids and restores called and uncalled sequence state', :aggregate_failures do
      original_last_values = [called_sequence, uncalled_sequence].index_with do |name|
        pg_last_value(name)
      end
      expect(original_last_values[called_sequence]).to eq('123')
      expect(original_last_values[uncalled_sequence]).to be_nil

      saved_sequences = described_class.reserve!(described_class::FIRST_ID)
      begin
        expect(nextval(called_sequence)).to eq(described_class::FIRST_ID.to_s)
        expect(nextval(uncalled_sequence)).to eq(described_class::FIRST_ID.to_s)
      ensure
        described_class.restore!(saved_sequences)
      end

      expect(pg_last_value(called_sequence)).to eq(original_last_values[called_sequence])
      expect(pg_last_value(uncalled_sequence)).to eq(original_last_values[uncalled_sequence])
    end

    def nextval(name)
      connection.select_value("SELECT nextval('public.#{name}')::text")
    end

    def pg_last_value(name)
      connection.select_value(
        "SELECT last_value::text FROM pg_sequences WHERE schemaname = 'public' AND sequencename = '#{name}'"
      )
    end
  end

  describe 'RSpec hooks' do
    it 'reserves and restores once for a generator with nested groups', :aggregate_failures do
      file_path = './ee/spec/frontend/fixtures/example_integration.rb'
      allow(described_class).to receive(:first_id_for).with(file_path).and_return(described_class::FIRST_ID)
      allow(described_class).to receive(:reserve!).and_return({})
      allow(described_class).to receive(:restore!)
      allow(RSpec.configuration).to receive(:apply_derived_metadata_to).and_wrap_original do |original, metadata|
        original.call(metadata)
        metadata[:file_path] = file_path
      end

      group = RSpec::Core::ExampleGroup.describe('integration generator') do
        it('runs a top-level example') { expect(self.class.top_level?).to be(true) }

        context 'with a nested group' do
          it('runs a nested example') { expect(self.class.top_level?).to be(false) }
        end
      end
      # Keep the outer suite from running the inline group again after this example's stubs are gone.
      RSpec.world.example_groups.delete(group)

      expect(group.run).to be(true)
      expect(described_class).to have_received(:reserve!).once.with(described_class::FIRST_ID)
      expect(described_class).to have_received(:restore!).once.with({})
    end
  end
end
