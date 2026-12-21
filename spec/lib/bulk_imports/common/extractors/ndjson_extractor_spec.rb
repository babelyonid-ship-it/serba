# frozen_string_literal: true

require 'spec_helper'
require 'zlib'

RSpec.describe BulkImports::Common::Extractors::NdjsonExtractor, feature_category: :importers do
  let_it_be(:tmpdir) { Dir.mktmpdir }
  let_it_be(:import, freeze: false) { create(:bulk_import) }
  let_it_be(:config) { create(:bulk_import_configuration, bulk_import: import) }
  let_it_be(:entity, freeze: false) { create(:bulk_import_entity, :with_portable, bulk_import: import) }
  let_it_be(:tracker) { create(:bulk_import_tracker, entity: entity) }
  let_it_be(:context) { BulkImports::Pipeline::Context.new(tracker) }

  subject { described_class.new(relation: 'labels') }

  before do
    allow(FileUtils).to receive(:rm_rf).with(any_args).and_call_original

    subject.instance_variable_set(:@tmpdir, tmpdir)
  end

  after(:all) do
    FileUtils.rm_rf(tmpdir)
  end

  describe '#extract' do
    before do
      # The shared tmpdir may have been removed by #remove_tmpdir, and gunzip refuses to overwrite
      # the file decompressed by an earlier example
      FileUtils.mkdir_p(tmpdir)
      FileUtils.rm_f(File.join(tmpdir, 'labels.ndjson'))

      Zlib::GzipWriter.open(File.join(tmpdir, 'labels.ndjson.gz')) do |gz|
        gz.write [
          '{"title": "Title 1","description": "Description 1","type":"GroupLabel"}',
          '{"title": "Title 2","description": "Description 2","type":"GroupLabel"}'
        ].join("\n")
      end

      expect(BulkImports::FileDownloadService).to receive(:for_context)
        .with(
          context: context,
          relation: 'labels',
          tmpdir: tmpdir,
          filename: 'labels.ndjson.gz')
        .and_return(instance_double(BulkImports::FileDownloadService, execute: nil))
    end

    it 'returns ExtractedData', :aggregate_failures do
      extracted_data = subject.extract(context)

      expect(extracted_data).to be_instance_of(BulkImports::Pipeline::ExtractedData)
      expect(extracted_data.data.to_a).to contain_exactly(
        [{ "title" => "Title 1", "description" => "Description 1", "type" => "GroupLabel" }, 0],
        [{ "title" => "Title 2", "description" => "Description 2", "type" => "GroupLabel" }, 1]
      )
    end

    context 'when a line exceeds the maximum record size' do
      before do
        stub_application_setting(max_import_record_size: 1)

        Zlib::GzipWriter.open(File.join(tmpdir, 'labels.ndjson.gz')) do |gz|
          gz.write [
            '{"title": "Title 1","type":"GroupLabel"}',
            %({"title": "#{'a' * 1.megabyte}","type":"GroupLabel"}),
            '{"title": "Title 3","type":"GroupLabel"}'
          ].join("\n")
        end
      end

      it 'yields the oversized error in place of the line and keeps the other lines' do
        extracted_data = subject.extract(context)

        expect(extracted_data.data.to_a).to match([
          [{ "title" => "Title 1", "type" => "GroupLabel" }, 0],
          [nil, 1, an_instance_of(Gitlab::ImportExport::Error)],
          [{ "title" => "Title 3", "type" => "GroupLabel" }, 2]
        ])
      end
    end
  end

  describe '#raise_deferred_extraction_error_for_entry' do
    it 'raises the error deferred for the entry' do
      error = Gitlab::ImportExport::Error.new('JSON exceeds 1 MiB limit in labels.ndjson')

      expect { subject.raise_deferred_extraction_error_for_entry([nil, 1, error]) }.to raise_error(error)
    end

    it 'does nothing for an entry without a deferred error' do
      expect { subject.raise_deferred_extraction_error_for_entry([{ 'title' => 'Title 1' }, 0]) }
        .not_to raise_error
    end
  end

  describe '#remove_tmpdir' do
    it 'removes tmp dir' do
      expect(FileUtils).to receive(:rm_rf).with(tmpdir).once

      subject.remove_tmpdir
    end
  end
end
