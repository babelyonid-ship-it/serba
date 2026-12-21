# frozen_string_literal: true

module Security
  module DependencyFirewallPolicies
    class FallbackBehavior
      DEFAULT_ACTIONS = {
        package_unknown: 'allow',
        version_unknown: 'allow',
        license_unknown: 'allow',
        age_unknown: 'allow',
        evaluation_failed: 'block'
      }.freeze

      def initialize(fallback_behavior)
        @fallback_behavior = fallback_behavior || {}
      end

      # @raise [KeyError] when `fallback_case` is not a known case
      def action_for(fallback_case)
        fallback_behavior.fetch(fallback_case) { DEFAULT_ACTIONS.fetch(fallback_case) }
      end

      private

      attr_reader :fallback_behavior
    end
  end
end
