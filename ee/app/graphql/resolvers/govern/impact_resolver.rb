# frozen_string_literal: true

module Resolvers
  module Govern
    class ImpactResolver < BaseResolver
      UnmappedReasonError = Class.new(StandardError)

      UNMAPPED_REASON_MESSAGE = 'Could not complete the policy store request'

      authorize_granular_token permissions: :read_govern_policy,
        boundaries: [
          { boundary: :itself, boundary_type: :group },
          { boundary: :instance, boundary_type: :instance }
        ]

      type ::Types::Govern::PolicyImpactType, null: true

      argument :policy_id, GraphQL::Types::String,
        required: false,
        validates: { format: { with: ::Govern::PolicyStore::LegacyId::PATTERN }, allow_blank: true },
        experiment: { milestone: '19.7' },
        description: 'ID of the saved policy to analyze. Impact is available only for a saved policy.'

      # Reasons the caller can act on surface as errors; the gates return null
      # like the policies field does.
      ERROR_REASONS = [:invalid, :not_found, :unsupported_container].freeze
      NULL_REASONS = [:experiment_not_active, :forbidden].freeze

      def resolve(policy_id: nil)
        response = ::Security::SecurityOrchestrationPolicies::PolicyStore::ImpactService
          .new(container: object, current_user: current_user, params: { policy_id: policy_id.presence&.to_i })
          .execute

        if response.error?
          return if NULL_REASONS.include?(response.reason)

          raise GraphQL::ExecutionError, response.message if ERROR_REASONS.include?(response.reason)

          # Carries the rate_limited error type, so the SLI does not count a refused
          # preview as a server error and clients read the retry delay.
          if response.reason == :rate_limited
            raise ::Gitlab::Graphql::Errors::RateLimitedError.new(
              response.message,
              limit: ::Security::SecurityOrchestrationPolicies::PolicyStore::ImpactService::RATE_LIMIT_KEY
            )
          end

          # Mirror the policies field: track the unmapped reason and surface a generic
          # error rather than collapsing service failures into the same null the gates produce.
          ::Gitlab::ErrorTracking.track_exception(
            UnmappedReasonError.new("Unmapped policy store reason: #{response.reason}"),
            service_message: response.message
          )

          raise GraphQL::ExecutionError, UNMAPPED_REASON_MESSAGE
        end

        response.payload[:impact]
      end
    end
  end
end
