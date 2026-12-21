# frozen_string_literal: true

module Gitlab
  module PerformanceBar
    # `after` runs in an ensure in Grape::Middleware::Base#call!, so error
    # responses that never reach the formatter still save their profile here.
    class SaveProfile < ::Grape::Middleware::Base
      def after
        Peek.adapter.save(env['action_dispatch.request_id'])

        # Grape uses a non-nil return value from after as the response.
        nil
      rescue ::Redis::BaseError, ::RedisClient::Error => e
        Gitlab::ErrorTracking.track_exception(e)
        nil
      end
    end
  end
end
