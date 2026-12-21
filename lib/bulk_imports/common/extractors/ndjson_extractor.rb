# frozen_string_literal: true

module BulkImports
  module Common
    module Extractors
      class NdjsonExtractor
        def initialize(relation:)
          @relation = relation
          @tmpdir = Dir.mktmpdir
        end

        def extract(context)
          download_service(context).execute
          decompression_service(context).execute

          records = ndjson_reader.consume_relation('', relation, skip_oversized_lines: true)

          BulkImports::Pipeline::ExtractedData.new(data: records)
        end

        def raise_deferred_extraction_error_for_entry(entry)
          # Some errors are deferred during #extract so that other valid entries may be processed without
          # restarting the whole extraction process for each invalid line (download, decompress, etc).
          # Allow callers iterating over extracted data to raise these without callers knowing extracted data schema.
          _relation_hash, _relation_index, deferred_error = entry

          raise deferred_error if deferred_error
        end

        def remove_tmpdir
          FileUtils.rm_rf(tmpdir)
        end

        private

        attr_reader :relation, :tmpdir

        def filename
          "#{relation}.ndjson.gz"
        end

        def download_service(context)
          @download_service ||= BulkImports::FileDownloadService.for_context(
            context: context,
            relation: relation,
            tmpdir: tmpdir,
            filename: filename
          )
        end

        def decompression_service(context)
          @decompression_service ||= BulkImports::FileDecompressionService.new(
            tmpdir: tmpdir, filename: filename, context: context
          )
        end

        def ndjson_reader
          @ndjson_reader ||= Gitlab::ImportExport::Json::NdjsonReader.new(tmpdir)
        end
      end
    end
  end
end
