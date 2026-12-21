# frozen_string_literal: true

module Gitlab
  module Database
    class IncreaseCellSequencesRange
      include ::Gitlab::Loggable

      CLAIM_THRESHOLD_PERCENT = 50

      def initialize(sequence_names, output: $stdout)
        @sequence_names = sequence_names
        @cell_service = Gitlab::TopologyServiceClient::CellService.new
        @output = output
      end

      def execute
        sequence_ranges = cell_service.cell_sequence_ranges
        return unless sequence_ranges.present?

        # Claim before altering any sequence, so that a failed claim leaves every sequence unchanged.
        sequence_ranges = claim_sequence_range!(sequence_ranges) if claim_needed?(sequence_ranges)

        EachDatabase.each_connection(include_shared: false) do |connection, database_name|
          fetch_sequences_state(connection).each do |sequence_name, last_value, _min_value, max_value|
            next unless last_value.present? # last_value will be null for sequences not being used yet

            sequence_range = next_sequence_range(sequence_ranges, last_value, max_value)

            unless sequence_range.present?
              Gitlab::AppLogger.info(
                build_structured_payload_labkit(
                  message: 'No additional sequence range could be found for the sequence',
                  Labkit::Fields::ADDITIONAL_DETAILS => "sequence_name: #{sequence_name}"
                )
              )
              output.puts "#{database_name}: no next sequence range for #{sequence_name}, left in its range"
              next
            end

            AlterCellSequencesRange.new(
              sequence_range.minval.to_i,
              sequence_range.maxval.to_i,
              connection,
              sequence_names: sequence_name
            ).execute

            output.puts "#{database_name}: moved #{sequence_name} to #{sequence_range.minval}..#{sequence_range.maxval}"
          end
        end
      end

      private

      attr_reader :sequence_names, :cell_service, :output

      # @note 10_000 is added as a delta. A range above the current maxval is always the next one,
      #   so that a sequence close to its maxval can move to a range that starts right after it.
      def next_sequence_range(sequence_ranges, last_value, max_value)
        sequence_ranges.find do |sequence_range|
          sequence_range.minval > (last_value + 10_000) || sequence_range.minval > max_value
        end
      end

      # @note A claimed range is never handed out again, so claim only for a sequence
      #   that has no next range and less than CLAIM_THRESHOLD_PERCENT of its current range left.
      def claim_needed?(sequence_ranges)
        claim_needed = false

        EachDatabase.each_connection(include_shared: false) do |connection, _database_name|
          claim_needed ||= fetch_sequences_state(connection).any? do |row|
            _sequence_name, last_value, min_value, max_value = row
            next false unless last_value.present?
            next false if next_sequence_range(sequence_ranges, last_value, max_value).present?

            remaining = max_value - last_value
            range_size = max_value - min_value + 1

            remaining * 100 < range_size * CLAIM_THRESHOLD_PERCENT
          end
        end

        claim_needed
      end

      def claim_sequence_range!(sequence_ranges)
        response = cell_service.claim_sequence_range(after_maxval: sequence_ranges.map(&:maxval).max)
        range = response.range

        Gitlab::AppLogger.info(build_structured_payload_labkit(message: 'Got a sequence range from ClaimSequenceRange'))
        output.puts "Sequence range from the Topology Service: #{range.minval}..#{range.maxval}"

        response.sequence_ranges
      rescue GRPC::BadStatus => e
        next_step =
          case e
          when GRPC::FailedPrecondition, GRPC::Unimplemented
            'If the ranges of this cell are in the Topology Service configuration, add a range there, ' \
              'then run the task again.'
          else
            'Running the task again is safe.'
          end

        raise "Claiming a sequence range from the Topology Service failed (#{e.class.name.demodulize}: " \
          "#{e.details}). No sequence was changed. #{next_step}"
      end

      def fetch_sequences_state(connection)
        quoted_names = sequence_names.map { |name| connection.quote(name) }.join(', ')

        connection.exec_query(<<~SQL).rows
          SELECT sequencename, last_value, min_value, max_value
          FROM pg_sequences
          WHERE sequencename IN (#{quoted_names})
        SQL
      end
    end
  end
end
