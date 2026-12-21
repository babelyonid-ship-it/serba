# frozen_string_literal: true

module Authn
  module IamService
    # Records the duration and gRPC status of every IAM call made by Rails, as seen from
    # the Rails side. Labels mirror the IAM server's own gRPC metrics.
    class MetricsInterceptor < GRPC::ClientInterceptor
      extend ::Gitlab::Utils::Override
      include ::Gitlab::Utils::StrongMemoize

      DURATION_BUCKETS = [0.001, 0.005, 0.01, 0.025, 0.05, 0.1, 0.25, 0.5, 1, 2.5, 5, 10, 15, 20].freeze

      override :request_response
      def request_response(method: nil, **)
        start_time = ::Gitlab::Metrics::System.monotonic_time
        code = GRPC::Core::StatusCodes::UNKNOWN

        response = yield
        code = GRPC::Core::StatusCodes::OK
        response
      rescue GRPC::BadStatus => e
        code = e.code
        raise
      ensure
        record(method, code, ::Gitlab::Metrics::System.monotonic_time - start_time)
      end

      private

      def record(method, code, duration)
        service, method_name = split_method(method)
        labels = {
          grpc_service: service,
          grpc_method: method_name,
          grpc_code: ::Labkit::Logging::GRPC::ServerInterceptor::CODE_STRINGS.fetch(code, 'Unknown')
        }

        duration_histogram.observe(labels, duration)
        calls_counter.increment(labels)
      rescue StandardError => e
        ::Gitlab::ErrorTracking.track_exception(e, grpc_method: method)
      end

      def split_method(method)
        parts = method.to_s.split('/')
        return %w[unknown unknown] if parts.size < 3

        [parts[1], parts[2]]
      end

      def duration_histogram
        ::Gitlab::Metrics.histogram(
          :iam_grpc_client_handling_seconds, 'Duration of IAM gRPC calls made by Rails', {}, DURATION_BUCKETS
        )
      end
      strong_memoize_attr :duration_histogram

      def calls_counter
        ::Gitlab::Metrics.counter(:iam_grpc_client_handled_total, 'IAM gRPC calls made by Rails', {})
      end
      strong_memoize_attr :calls_counter
    end
  end
end
