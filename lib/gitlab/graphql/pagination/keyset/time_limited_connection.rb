# frozen_string_literal: true

module Gitlab
  module Graphql
    module Pagination
      module Keyset
        # Loads the page under the fast read statement timeout, and turns a timeout into a GraphQL error with
        # `extensions.code`.
        class TimeLimitedConnection < Connection
          def initialize(items, error_message:, error_code:, **kwargs)
            super(items, **kwargs)
            @error_message = error_message
            @error_code = error_code
          end

          private

          attr_reader :error_message, :error_code

          def limited_nodes
            # nodes, has_next_page and end_cursor all call this, so memoize the timeout too and run the query once.
            raise timeout_error if @timed_out
            return @time_limited_nodes if defined?(@time_limited_nodes)

            @time_limited_nodes = ApplicationRecord.with_fast_read_statement_timeout { super } # rubocop:disable Performance/ActiveRecordSubtransactionMethods -- GraphQL reads run outside a transaction
          rescue ActiveRecord::QueryCanceled => e # rubocop:disable Database/RescueQueryCanceled -- used with fast_read_statement_timeout so a slow page fails fast with a clear error
            Gitlab::ErrorTracking.log_exception(e)

            @timed_out = true
            raise timeout_error
          end

          # @note A new error per raise: graphql-ruby sets `path` once and records each raise, so reuse duplicates it.
          def timeout_error
            GraphQL::ExecutionError.new(error_message, extensions: { code: error_code })
          end
        end
      end
    end
  end
end
