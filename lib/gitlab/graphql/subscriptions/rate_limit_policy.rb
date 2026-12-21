# frozen_string_literal: true

module Gitlab
  module Graphql
    module Subscriptions
      # The rate limit a subscription declares with `rate_limit`. Each trigger is one event against the limit,
      # and `scope` gets the trigger's arguments and object.
      class RateLimitPolicy
        attr_reader :key

        def initialize(key, scope)
          @key = key
          @scope = scope
        end

        def scope_for(args, object)
          scope.call(args, object)
        end

        # Counts the event against the budget of a scope built by `scope_for`.
        def throttled?(scope)
          Gitlab::ApplicationRateLimiter.throttled?(key, scope: scope)
        end

        # Reads the budget without counting the event.
        def exhausted?(args, object)
          Gitlab::ApplicationRateLimiter.peek(key, scope: scope_for(args, object))
        end

        private

        attr_reader :scope
      end
    end
  end
end
