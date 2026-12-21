# frozen_string_literal: true

module Security
  module DependencyFirewall
    class PolicyEvaluator
      include Gitlab::Utils::StrongMemoize

      def initialize(project, current_user)
        @project = project
        @current_user = current_user
      end

      # example PURL breakdown for maven/org.apache.xmlgraphics/batik-anim@1.9.1
      # name: org.apache.xmlgraphics/batik-anim
      # purl_type: maven
      # version: 1.9.1 (optional)
      def evaluate(
        name, purl_type:, version: nil, licenses: [], license_coverage: nil, vulnerabilities: [],
        malicious_packages: [], release_date: nil
      )
        return [] unless Availability.access_enabled?(project)

        return [no_policies_result] if policies.empty?

        evaluate_policies(
          { name: name, purl_type: purl_type, version: version },
          {
            licenses: licenses,
            fallback_cases: fallback_cases(license_coverage) + age_fallback_cases(release_date),
            version_unparseable: license_coverage.present? && !license_coverage[:version_parseable],
            vulnerabilities: vulnerabilities,
            malicious_packages: malicious_packages,
            release_date: release_date
          }
        )
      end

      # @note Lets the caller skip the release date lookup, which is a database query.
      # @return [Boolean]
      def release_date_required?
        return false unless age_rules_enabled?

        preload_rules
        policies.any? { |security_policy| security_policy.dependency_firewall_policy.rules.any?(&:age_rule?) }
      end

      # @return [Boolean] true when the current user bypasses any enabled policy
      def bypassed?
        bypass_reasons.values.any?
      end

      # @return [Array<String>] the checksums of the enabled policies, sorted
      def policy_checksums
        policies.map(&:checksum).sort
      end

      private

      attr_reader :project, :current_user

      # Lets the caller distinguish an evaluation that happened from one that never could: with no
      # policy linked, no rule ran, so allowing is the absence of a verdict rather than a verdict.
      def no_policies_result
        build_result(::Security::DependencyFirewallPolicies::Rule::ACTION_ALLOWED,
          ::Security::DependencyFirewallPolicies::Rule::REASON_NO_POLICIES)
      end

      def fallback_cases(license_coverage)
        rule = ::Security::DependencyFirewallPolicies::Rule
        return [] if license_coverage.blank? || !Availability.fallback_behavior_enabled?(project)
        return [rule::REASON_PACKAGE_UNKNOWN] unless license_coverage[:package_found]

        [
          (rule::REASON_VERSION_UNKNOWN unless license_coverage[:version_found]),
          (rule::REASON_LICENSE_UNKNOWN unless license_coverage[:license_known])
        ].compact
      end

      # @note Same flag gate as fallback_cases, so package_unknown can win over age_unknown when the caller
      #   also passes license_coverage.
      def age_fallback_cases(release_date)
        return [] if release_date&.known? || !Availability.fallback_behavior_enabled?(project)

        [::Security::DependencyFirewallPolicies::Rule::REASON_AGE_UNKNOWN]
      end

      def evaluate_policies(package, metadata)
        preload_rules

        firewall_policies = policies.map { |policy| [policy, policy.dependency_firewall_policy] }
        hits = allow_hits(package, firewall_policies)

        firewall_policies.map do |security_policy, policy|
          allow_hit = lifting_allow_hit(hits, security_policy)

          evaluate_policy(policy, package, metadata, bypass_reasons[security_policy.id], allow_hit)
            .merge(policy_name: policy.name, security_policy: security_policy)
        end
      end

      def evaluate_policy(policy, package, metadata, bypass_reason, allow_hit)
        allowed = ::Security::DependencyFirewallPolicies::Rule::ACTION_ALLOWED

        return build_result(allowed, bypass_reason) if bypass_reason

        # Every rule soft-deleted leaves nothing to evaluate. Reporting REASON_NO_MATCHES here would
        # claim rules ran and matched nothing.
        if policy.rules.none?
          return build_result(allowed, ::Security::DependencyFirewallPolicies::Rule::REASON_NO_RULES)
        end

        metadata = policy_metadata(policy, metadata)
        result = policy_result(matching_rules(policy, package, metadata, allow_listed: allow_hit.present?),
          policy.enforcement_type)
        return result unless allow_hit && result[:action] == allowed

        build_result(allowed, ::Security::DependencyFirewallPolicies::Rule::REASON_ALLOW_LISTED,
          details: allow_listed_details(policy, package, metadata, allow_hit))
      end

      def policy_metadata(policy, metadata)
        fallbacks = metadata[:fallback_cases].index_with do |fallback_case|
          policy.fallback_behavior.action_for(fallback_case)
        end

        metadata.merge(fallbacks: fallbacks)
      end

      def allow_listed_details(policy, package, metadata, allow_hit)
        lifted = policy_result(matching_rules(policy, package, metadata), policy.enforcement_type)
        return allow_hit[:details] if lifted[:action] == ::Security::DependencyFirewallPolicies::Rule::ACTION_ALLOWED

        allow_hit[:details].merge(lifted: lifted.slice(:action, :reason, :matched_rules))
      end

      def matching_rules(policy, package, metadata, allow_listed: false)
        package_version_rules, other_rules = policy.rules.partition(&:package_version_rule?)

        (package_version_rules + other_rules).filter_map do |rule|
          next if rule.package_version_rule? && !package_version_rules_enabled?
          next if allow_listed && !rule.package_version_rule?
          next if rule.age_rule? && !age_rules_enabled?

          rule.evaluate(package, metadata: metadata)&.merge(rule: rule)
        end
      end

      # @note A policy whose own denied entries match the package gives no hit: its deny comes before its allow.
      def allow_hits(package, firewall_policies)
        return [] unless package_version_rules_enabled?

        hits = firewall_policies.filter_map do |security_policy, policy|
          rule = policy.rules.find(&:package_version_rule?)
          entry = rule&.allowed_entry(package)
          next unless entry
          next if rule.apply(package)[:action] == ::Security::DependencyFirewallPolicies::Rule::ACTION_DENIED

          { security_policy: security_policy, details: { allowed_by: allowed_by(policy, entry) } }
        end
        return hits if hits.empty?

        preload_policy_configurations
        hits.each { |hit| hit[:level] = policy_level(hit[:security_policy]) }
          .sort_by { |hit| [hit[:level], hit[:security_policy].id] }
      end

      def lifting_allow_hit(hits, security_policy)
        return if hits.empty?

        level = policy_level(security_policy)
        hits.find { |hit| hit[:level] <= level && lifts_enforcement?(hit[:security_policy], security_policy) }
      end

      def lifts_enforcement?(allowing_policy, lifted_policy)
        return true unless allowing_policy.warn_mode?

        lifted_policy.warn_mode?
      end

      def allowed_by(policy, entry)
        { policy_name: policy.name, name: entry[:name], version: entry[:version], reason: entry[:reason] }.compact
      end

      # @note Lower is higher up: 0 for the centralized policy group, the depth of any other group, and
      #   infinity for a project.
      def policy_level(security_policy)
        configuration = security_policy.security_orchestration_policy_configuration
        return Float::INFINITY unless configuration.namespace?
        return 0 if configuration.namespace_id == csp_namespace_id

        configuration.namespace.traversal_ids.size
      end

      # @note Nil when no group is designated or centralized policies are unavailable, as on GitLab.com. Reads
      #   the setting without creating it, as this runs on package downloads.
      def csp_namespace_id
        setting = ::Security::PolicySetting.find_in_organization(project.organization)
        setting.csp_namespace_id if setting&.csp_enabled?
      end
      strong_memoize_attr :csp_namespace_id

      # @note Runs only once an allowed entry matches, so evaluations without one load no configurations.
      def preload_policy_configurations
        ActiveRecord::Associations::Preloader.new(
          records: policies, associations: { security_orchestration_policy_configuration: :namespace }
        ).call

        nil
      end

      def package_version_rules_enabled?
        Availability.package_version_rules_enabled?(project)
      end
      strong_memoize_attr :package_version_rules_enabled?

      def age_rules_enabled?
        Availability.age_rules_enabled?(project)
      end
      strong_memoize_attr :age_rules_enabled?

      # @return [Array<Security::Policy>] the enabled policies, without their rules
      def policies
        return [] unless project

        project.security_policies.enabled.type_dependency_firewall_policy.to_a
      end
      strong_memoize_attr :policies

      # @return [void]
      def preload_rules
        ActiveRecord::Associations::Preloader.new(
          records: policies, associations: :undeleted_dependency_firewall_policy_rules
        ).call

        nil
      end

      # @return [Hash{Integer => Symbol, nil}] each policy's bypass reason for the current user, by policy ID
      def bypass_reasons
        policies.to_h do |security_policy|
          bypass_settings = security_policy.dependency_firewall_policy.bypass_settings
          reason = if bypass_settings.user_bypassed?(current_user)
                     :user_bypassed
                   elsif bypass_settings.access_token_bypassed?(current_user)
                     :token_bypassed
                   end

          [security_policy.id, reason]
        end
      end
      strong_memoize_attr :bypass_reasons

      def policy_result(matched_rules, enforcement_type)
        denied_rules = matched_rules.select { |rule| rule[:action] == ::Security::DependencyFirewallPolicies::Rule::ACTION_DENIED }
        return denied_result(denied_rules, enforcement_type) if denied_rules.any?

        # A rule can ask for a warning even in an enforced policy, for example fallback_behavior.age_unknown: warn.
        warned_action = ::Security::DependencyFirewallPolicies::Rule::ACTION_WARNED
        warned_rules = matched_rules.select { |rule| rule[:action] == warned_action }
        return violation_result(warned_action, known_results_first(warned_rules)) if warned_rules.any?

        if matched_rules.empty?
          return build_result(
            ::Security::DependencyFirewallPolicies::Rule::ACTION_ALLOWED,
            ::Security::DependencyFirewallPolicies::Rule::REASON_NO_MATCHES)
        end

        fallback_rule = matched_rules.find do |rule|
          ::Security::DependencyFirewallPolicies::Rule.fallback_reason?(rule[:reason])
        end

        if fallback_rule
          return build_result(::Security::DependencyFirewallPolicies::Rule::ACTION_ALLOWED, fallback_rule[:reason])
        end

        all_rules_exceptions = matched_rules.all? do |rule|
          rule[:action] == ::Security::DependencyFirewallPolicies::Rule::ACTION_ALLOWED &&
            rule[:reason] == ::Security::DependencyFirewallPolicies::Rule::REASON_EXCEPTION
        end

        if all_rules_exceptions
          return build_result(
            ::Security::DependencyFirewallPolicies::Rule::ACTION_ALLOWED,
            ::Security::DependencyFirewallPolicies::Rule::REASON_EXCEPTION)
        end

        build_result(
          ::Security::DependencyFirewallPolicies::Rule::ACTION_ALLOWED,
          ::Security::DependencyFirewallPolicies::Rule::REASON_EVALUATION)
      end

      def denied_result(denied_rules, enforcement_type)
        rule = ::Security::DependencyFirewallPolicies::Rule
        denied_rules = known_results_first(denied_rules)

        # Default to 'enforced' (denied) if nil/missing for security
        return violation_result(rule::ACTION_DENIED, denied_rules) unless enforcement_type == 'warn'

        violation_result(rule::ACTION_WARNED, denied_rules,
          would_have_blocked: rule.fallback_reason?(denied_rules.first[:reason]))
      end

      def known_results_first(results)
        fallbacks, known = results.partition do |result|
          ::Security::DependencyFirewallPolicies::Rule.fallback_reason?(result[:reason])
        end

        known.presence || fallbacks
      end

      def violation_result(action, rules, would_have_blocked: false)
        reason = rules.first[:reason]
        details = rules.first[:details]
        if ::Security::DependencyFirewallPolicies::Rule.fallback_reason?(reason)
          details = details.to_h.merge(
            reason: rules.map { |rule| rule.dig(:details, :reason) || rule[:reason].to_s.tr('_', ' ') }.uniq.join(', ')
          )
        end

        result = build_result(action, reason,
          matched_rule: rules.first[:rule],
          # rubocop:disable Rails/Pluck -- plain Array of evaluation hashes, not a relation
          matched_rules: rules.map { |rule| rule[:rule] },
          # rubocop:enable Rails/Pluck
          details: details)
        result[:would_have_blocked] = true if would_have_blocked
        result
      end

      def build_result(action, reason, matched_rule: nil, matched_rules: nil, details: nil)
        result = { action: action, reason: reason }
        result[:matched_rule] = matched_rule if matched_rule
        result[:matched_rules] = matched_rules if matched_rules
        result[:details] = details if details
        result
      end
    end
  end
end
