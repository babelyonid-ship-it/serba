# frozen_string_literal: true

module Gitlab
  module SubscriptionPortal
    # Outcome of POST /api/v1/billing/usage/trials. `Error` is raised only for
    # protocol/deployment failures the caller cannot map to a user-facing message.
    class StartProductTrialResponse < Data.define(
      :success,
      :error_code,
      :error_message,
      :refusal_codes
    )
      Error = Class.new(StandardError)

      ERROR_CODES = %i[trial_already_active ineligible not_found].freeze
      REFUSED_CODES = %i[ineligible not_found].freeze

      # A 422 body can hold any text, so analytics keeps only these known CustomersDot codes.
      REFUSAL_REASONS = %w[
        plan_not_eligible subscription_not_allowed subscription_not_active online_cloud_license_required
        self_serve_not_offered trial_not_configured trial_window_passed trial_window_unknown
        deployment_type_not_supported feature_not_enabled
      ].freeze
      # CustomersDot sends this refusal as text, not as a code.
      TEXT_REFUSAL_REASONS = { 'Trial provisioning is currently disabled' => 'feature_not_enabled' }.freeze

      def initialize(success:, error_code: nil, error_message: nil, refusal_codes: [])
        validate_error_code!(success, error_code)
        super
      end

      def success?
        success
      end

      # @note A 409 means a trial exists, so only these codes are refusals.
      def refused?
        error_code.in?(REFUSED_CODES)
      end

      # @note Unknown text maps to 'other', so free text never reaches analytics.
      def refusal_reason
        return error_code.to_s if refusal_codes.empty?

        codes = refusal_codes.map { |code| TEXT_REFUSAL_REASONS.fetch(code, code) }
        codes.find { |code| code.in?(REFUSAL_REASONS) } || 'other'
      end

      private

      def validate_error_code!(success, error_code)
        return if success && error_code.nil?
        return if !success && ERROR_CODES.include?(error_code)

        raise ArgumentError,
          "Invalid start-trial result: success=#{success.inspect}, error_code=#{error_code.inspect} " \
            "(failures expect one of #{ERROR_CODES.inspect})"
      end
    end
  end
end
