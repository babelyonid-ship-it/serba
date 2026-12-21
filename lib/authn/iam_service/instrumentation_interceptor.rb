# frozen_string_literal: true

module Authn
  module IamService
    # Adds the count and total duration of IAM gRPC calls to the request and Sidekiq logs.
    class InstrumentationInterceptor < GRPC::ClientInterceptor
      extend ::Gitlab::Utils::Override

      override :request_response
      def request_response(**)
        start_time = ::Gitlab::Metrics::System.monotonic_time

        yield
      ensure
        ::Gitlab::Instrumentation::IamService.add_call(
          duration: ::Gitlab::Metrics::System.monotonic_time - start_time
        )
      end
    end
  end
end
