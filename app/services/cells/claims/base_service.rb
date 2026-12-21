# frozen_string_literal: true

module Cells
  module Claims
    class BaseService
      GRPC_QUERY_TIMEOUT_IN_SECONDS = 10
      GRPC_RETRIES = 3
      GRPC_RETRY_BASE_INTERVAL = 0.5
      GRPC_RETRIABLE_ERRORS = [GRPC::DeadlineExceeded, GRPC::Unavailable].freeze
      MAX_GRPC_MESSAGE_BYTES = 10.megabytes
      # Maximum number of records (creates + destroys) per begin_update call.
      # When Rails has a sparse range and TS has a dense range, list_records may accumulate
      # thousands of records for deletion. Without a per-chunk record cap, a single commit
      # can take too long and exceed the gRPC deadline.
      # A chunk only exceeds the cap when one source record has more records than the cap.
      MAX_RECORDS_PER_CHUNK = 2000
      # Estimated per-record protobuf overhead (subject, source, claim type, varint framing).
      # The claim value size is measured separately; this covers the remaining fixed-size fields.
      GRPC_PER_RECORD_OVERHEAD_BYTES = 200

      private

      attr_reader :model

      def claim_service
        @claim_service ||= Gitlab::TopologyServiceClient::ClaimService.instance
      end

      def claimable_model?
        Cells::Claimable.models_with_claims.include?(model)
      end

      def commit_changes(creates: [], destroys: [])
        return 0 if creates.empty? && destroys.empty?

        chunks = chunk_records(creates, destroys)

        chunks.each do |create_chunk, destroy_chunk|
          response = claim_service.begin_update(
            create_records: Cells::TransactionRecord.sanitize_records_for_grpc(create_chunk),
            destroy_records: Cells::TransactionRecord.sanitize_records_for_grpc(destroy_chunk),
            deadline: grpc_deadline
          )

          Retriable.retriable(
            on: GRPC_RETRIABLE_ERRORS, tries: GRPC_RETRIES, base_interval: GRPC_RETRY_BASE_INTERVAL
          ) do
            claim_service.commit_update(response.lease_uuid.value, deadline: grpc_deadline)
          end
        end

        chunks.size
      end

      # @note Topology Service applies a destroy and a create of the same claim as an update in place only
      #   within one begin_update call. A source record's records therefore share a chunk, and destroy-only
      #   source records go first.
      def chunk_records(creates, destroys)
        chunks = []
        current = { create: [], destroy: [] }
        current_size = 0
        current_count = 0

        group_records_by_source(creates, destroys).each do |group|
          group_size = group.sum { |_, record| estimate_record_size(record) }

          if current.values.any?(&:present?) &&
              (current_size + group_size > MAX_GRPC_MESSAGE_BYTES ||
                current_count + group.size > MAX_RECORDS_PER_CHUNK)
            chunks << [current[:create], current[:destroy]]
            current = { create: [], destroy: [] }
            current_size = 0
            current_count = 0
          end

          group.each { |type, record| current[type] << record }
          current_size += group_size
          current_count += group.size
        end

        chunks << [current[:create], current[:destroy]] if current.values.any?(&:present?)
        chunks
      end

      def group_records_by_source(creates, destroys)
        tagged = destroys.map { |r| [:destroy, r] } + creates.map { |r| [:create, r] }
        groups = tagged.group_by { |_, record| record[:source] }.values

        destroy_only, with_creates = groups.partition { |group| group.all? { |type, _| type == :destroy } }
        destroy_only + with_creates
      end

      # Conservative estimate: measures the variable-length claim value and adds a fixed overhead
      # for the remaining protobuf fields (subject, source, claim type, varint framing).
      # The fixed overhead (GRPC_PER_RECORD_OVERHEAD_BYTES = 200) is intentionally generous to
      # account for variation in other metadata fields without needing full protobuf serialization.
      def estimate_record_size(record)
        claim_value_size = record[:claim]&.values&.first.to_s.bytesize
        claim_value_size + GRPC_PER_RECORD_OVERHEAD_BYTES
      end

      def grpc_deadline
        GRPC::Core::TimeConsts.from_relative_time(GRPC_QUERY_TIMEOUT_IN_SECONDS)
      end
    end
  end
end
