# frozen_string_literal: true

module Security
  module DependencyFirewallPolicies
    class MaliciousRule < Rule
      def apply(_package, metadata: {})
        return unless malicious_rule?

        fallback_result(known_malicious_result(Array(metadata[:malicious_packages])), metadata,
          [REASON_PACKAGE_UNKNOWN, REASON_VERSION_UNKNOWN])
      end

      private

      def known_malicious_result(malicious_packages)
        return result(ACTION_ALLOWED) if malicious_packages.empty?

        result(denies_malicious? ? ACTION_DENIED : ACTION_ALLOWED)
      end

      def denies_malicious?
        denied.any? { |entry| entry[:is_malicious] }
      end
    end
  end
end
