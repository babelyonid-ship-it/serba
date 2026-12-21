# frozen_string_literal: true

module Gitlab
  module ImportExport
    module Json
      class NdjsonReader
        include Gitlab::Utils::StrongMemoize

        attr_reader :dir_path

        # Returns nil when the setting is 0, which means there is no limit
        def self.max_json_document_size
          size = Gitlab::CurrentSettings.max_import_record_size

          size.megabytes if size > 0
        end

        def initialize(dir_path)
          @dir_path = dir_path
          @consumed_relations = Set.new
        end

        def exist?
          Dir.exist?(@dir_path)
        end

        def consume_attributes(importable_path)
          # This reads from `tree/project.json`
          path = file_path("#{importable_path}.json")

          if !File.exist?(path) || Gitlab::Utils::FileInfo.linked?(path)
            raise Gitlab::ImportExport::Error, 'Invalid file'
          end

          data = File.read(path, max_json_size_with_error_buffer)
          json_decode_line(data, path).first
        end

        def consume_relation(importable_path, key, mark_as_consumed: true, skip_oversized_lines: false)
          Enumerator.new do |documents|
            next if mark_as_consumed && !@consumed_relations.add?("#{importable_path}/#{key}")

            # This reads from `tree/project/merge_requests.ndjson`
            path = file_path(importable_path, "#{key}.ndjson")

            next if !File.exist?(path) || Gitlab::Utils::FileInfo.linked?(path)

            process_as_valid_chunk = true
            line_number_offset = 0

            each_line(path).with_index do |line, line_num|
              line_num += line_number_offset

              if process_as_valid_chunk
                document = json_decode_line(line, path, line_num, raise_oversized_error: !skip_oversized_lines)
                documents << document

                process_as_valid_chunk = false if document.last.is_a?(StandardError) && !line_ends?(line)
              else
                # File.foreach with size limit breaks up oversized lines into chunks of the size limit. After the first
                # chunk records its error, all remaining chunks must be discarded until a newline character is reached.
                # When this happens, chunk index gets ahead of line number and must be offset for accuracy.
                line_number_offset -= 1
                process_as_valid_chunk = true if line_ends?(line)
              end
            end
          end
        end

        private

        # File.foreach treats a nil second argument as the line separator, so only pass a limit when there is one
        def each_line(path)
          return File.foreach(path) unless max_json_document_size

          File.foreach(path, max_json_size_with_error_buffer)
        end

        # Truncate file reads just above the limit to distinguish between oversized JSON and JSON exactly at the limit
        def max_json_size_with_error_buffer
          max_json_document_size + 1 if max_json_document_size
        end

        def max_json_document_size
          self.class.max_json_document_size
        end
        strong_memoize_attr :max_json_document_size

        def json_decode_line(string, path, line_number = 0, raise_oversized_error: true)
          json = Gitlab::Json.parse(string)

          [json, line_number]
        rescue JSON::ParserError => e
          Gitlab::ErrorTracking.log_exception(e)

          # Raise and stop parsing file if one record is malformed, the file may not be JSON/NDJSON format at all.
          # Continuing to parse may result in a huge number of errors for a file that would never parse.
          if max_json_document_size.nil? || string.chomp.bytesize <= max_json_document_size
            raise Gitlab::ImportExport::Error, 'Incorrect JSON format'
          end

          oversized_error = Gitlab::ImportExport::Error.new(
            "JSON exceeds #{ActiveSupport::NumberHelper.number_to_human_size(max_json_document_size)} limit " \
              "on line #{line_number + 1} in #{File.basename(path)}"
          )

          raise oversized_error if raise_oversized_error

          [nil, line_number, oversized_error]
        end

        def line_ends?(line)
          line.end_with?("\n")
        end

        def file_path(*path)
          File.join(dir_path, *path)
        end
      end
    end
  end
end
