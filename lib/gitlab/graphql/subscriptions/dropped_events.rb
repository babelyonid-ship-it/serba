# frozen_string_literal: true

module Gitlab
  module Graphql
    module Subscriptions
      module DroppedEvents
        # The counter has no scope label, because scopes are unbounded. The log line names the scope instead.
        SCOPE_FIELDS = {
          project: Labkit::Fields::GL_PROJECT_ID,
          namespace: Labkit::Fields::GL_NAMESPACE_ID
        }.freeze

        def self.count(subscription, reason, events = 1)
          counter.increment({ subscription: subscription.to_s.underscore, reason: reason.to_s }, events)
        end

        def self.log_enabled?
          Feature.enabled?(:log_graphql_subscription_dropped_events, :instance, type: :ops)
        end

        def self.log_rate_limited(subscription_class, rate_limit_key, scope)
          return unless log_enabled?

          payload = {
            Labkit::Fields::LOG_MESSAGE => 'GraphQL subscription event dropped by rate limit',
            Labkit::Fields::CLASS_NAME => name,
            'subscription' => subscription_class.graphql_name.camelize(:lower),
            'rate_limit_key' => rate_limit_key.to_s
          }

          Gitlab::ApplicationRateLimiter::LabkitAdapter.identifier_for(scope).each do |characteristic, id|
            field = SCOPE_FIELDS[characteristic]
            payload[field] = id.to_i if field
          end

          Gitlab::AppJsonLogger.info(payload)
        end

        def self.counter
          @counter ||= Gitlab::Metrics.counter(
            :gitlab_graphql_subscription_events_dropped_total,
            'Number of GraphQL subscription events dropped instead of triggered'
          )
        end
        private_class_method :counter
      end
    end
  end
end
