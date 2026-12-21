# frozen_string_literal: true

module Gitlab
  module Metrics
    # Not an SLI: the SLI boot hook is reused only to create the Dependency Firewall rate limiter's
    # Labkit checks_total series at zero. See https://gitlab.com/gitlab-org/gitlab/-/work_items/648684.
    module DependencyFirewallRateLimitSlis
      include Gitlab::Metrics::SliConfig

      puma_enabled!

      RATE_LIMIT_KEY = :dependency_firewall_evaluation
      ACTIONS = %w[allow block].freeze

      class << self
        # @note increase() can't see a series that first appears at 1, so the first block on each pod would be missed.
        #   Only the matched, error-free label sets are created: a real check of this limiter emits those.
        def initialize_slis!
          ACTIONS.each do |action|
            ::Labkit::RateLimit::Metrics.checks_total.increment(
              { rate_limiter: rate_limiter_name, action: action, matched: 'true', error: 'false' }, 0
            )
          end

          nil
        end

        private

        def rate_limiter_name
          ::Gitlab::ApplicationRateLimiter::LabkitAdapter::SupportedRateLimits.limiter_name(RATE_LIMIT_KEY)
        end
      end
    end
  end
end
