# frozen_string_literal: true

module Security
  module DependencyFirewall
    # Evaluates packages a job restored from the CI cache, which never pass through the job proxy.
    # With dependency_firewall_cache_verdict_reuse on, a stored verdict for the same package set is
    # reused until the project's policies or the package metadata checkpoints change. Off, every
    # call evaluates against current data.
    class EvaluateCachedPackagesService
      include ::Gitlab::Loggable
      include ::Gitlab::Utils::StrongMemoize

      MAX_PACKAGES = 1_000
      MAX_FIELD_LENGTH = 255
      OUTCOME_PRECEDENCE = %i[blocked warned allowed].freeze

      # Every dataset EnforcementService reads for a verdict.
      DATA_TYPES = %w[advisories malware_advisories licenses].freeze

      # EnforcementService reads package data through caches this long, which a checkpoint move does not clear.
      UPSTREAM_CACHE_TTL = [PackageMetadataCache::TTL, VerdictCache::TTL].max

      def initialize(project:, current_user:, packages:, session_id: nil)
        @project = project
        @current_user = current_user
        @packages = packages
        @session_id = session_id
      end

      def execute
        return error(:invalid_packages) unless valid_packages?
        return error(:not_enforced) unless Availability.enforced_for?(project)

        started_at = ::Gitlab::Metrics::System.monotonic_time

        # Read before evaluating, so data that changes mid-evaluation retires the verdict stored below.
        versions = current_versions
        entry = verdict_cache.read if versions
        miss_reason = miss_reason_for(entry, versions)
        cached = miss_reason.nil?
        verdict = entry.verdict if cached

        unless cached
          results = evaluate_each
          # A partial verdict could hide a blocked package, so one failure fails the whole check.
          return error(:evaluation_failed) if results.nil?

          verdict = build_verdict(results)
          store_skipped = store_verdict(verdict, versions)
        end

        ::Gitlab::Metrics::DependencyFirewallSlis.record_cache_evaluation(
          outcome: verdict[:outcome], cached: cached
        )
        log_evaluation(
          verdict, ::Gitlab::Metrics::System.monotonic_time - started_at, cached, miss_reason, store_skipped
        )

        ServiceResponse.success(payload: verdict)
      end

      private

      attr_reader :project, :current_user, :packages, :session_id

      def unique_packages
        packages.map { |pkg| pkg.to_h.symbolize_keys.slice(:ecosystem, :name, :version) }.uniq
      end
      strong_memoize_attr :unique_packages

      def ecosystems
        unique_packages.pluck(:ecosystem).uniq # rubocop:disable CodeReuse/ActiveRecord, Database/AvoidUsingPluckWithoutLimit -- Enumerable#pluck on the request's package hashes, at most MAX_PACKAGES
      end
      strong_memoize_attr :ecosystems

      def valid_packages?
        return false if unique_packages.empty? || unique_packages.size > MAX_PACKAGES

        unique_packages.all? do |pkg|
          pkg[:name].present? && pkg[:version].present? &&
            pkg.values_at(:name, :version).all? { |value| value.to_s.length <= MAX_FIELD_LENGTH } &&
            EvaluatePackageService::ECOSYSTEMS.include?(pkg[:ecosystem].to_s)
        end
      end

      def reuse_enabled?
        Feature.enabled?(:dependency_firewall_cache_verdict_reuse, project.root_ancestor)
      end

      def verdict_cache
        CachedPackagesVerdictCache.new(
          project: project, user: (current_user if bypassed?), packages: unique_packages
        )
      end
      strong_memoize_attr :verdict_cache

      def current_versions
        return unless reuse_enabled?
        return if age_rule_applies?

        { policy_fingerprint: policy_fingerprint, data_version: data_version }
      end

      # @note An age rule depends on the clock, which no stored verdict follows, and release dates are
      #   not looked up yet. Such a project is evaluated on every call.
      # @todo Reuse verdicts for projects with an age rule, expiring when the first age finding flips:
      #   https://gitlab.com/gitlab-org/gitlab/-/work_items/645252
      def age_rule_applies?
        return false unless Availability.age_rules_enabled?(project)

        policies.any? { |policy| policy.dependency_firewall_policy.rules.any?(&:age_rule?) }
      end
      strong_memoize_attr :age_rule_applies?

      def miss_reason_for(entry, versions)
        return (reuse_enabled? ? :age_rule : :reuse_disabled) unless versions
        return :no_cached_verdict if entry.nil?
        return :policy_changed if entry.policy_fingerprint != versions[:policy_fingerprint]

        :package_data_changed if entry.data_version != versions[:data_version]
      end

      # @note Returns :settle_window when the verdict was withheld because a checkpoint moved too recently.
      def store_verdict(verdict, versions)
        return unless versions
        return :settle_window unless checkpoint_state[:settled]

        verdict_cache.write(CachedPackagesVerdictCache::Entry.new(**versions, verdict: verdict))
        nil
      end

      # @note The rules are loaded only when age rules are enabled, as that check is the only reader of them.
      def policies
        scope = project.security_policies.enabled.type_dependency_firewall_policy
        scope = scope.preload_dependency_firewall_policy_rules if Availability.age_rules_enabled?(project)

        scope.to_a
      end
      strong_memoize_attr :policies

      # @note A bypassed user gets their own verdict; every user no policy bypasses shares one. The
      #   key follows the user's bypass status, so a revoked token moves them to the shared entry.
      def bypassed?
        settings = policies.map(&:bypass_settings)

        settings.any? { |setting| setting.user_bypassed?(current_user) } ||
          ::Security::DependencyFirewallPolicies::BypassSettings.access_token_bypassed?(settings, current_user)
      end
      strong_memoize_attr :bypassed?

      # @note A policy checksum covers its whole definition, rules and bypass settings included.
      def policy_fingerprint
        OpenSSL::Digest::SHA256.hexdigest(
          Gitlab::Json.dump([policies.map(&:checksum).sort, *Availability.rule_flags(project)])
        )
      end
      strong_memoize_attr :policy_fingerprint

      # @note Any sync of any dataset for these ecosystems moves a checkpoint and so retires the verdict.
      #   `settled` is false while a package metadata or verdict cache could still hold data from before the
      #   newest move, so a verdict evaluated now is not stored. It is read before the evaluation starts.
      def checkpoint_state
        positions = ::PackageMetadata::API.sync_positions(DATA_TYPES, ecosystems) # rubocop:disable Gitlab/PackageMetadataBoundary -- Reviewed PMDB reader, through PackageMetadata::API
        newest_move = positions.filter_map(&:last).max

        {
          data_version: positions.map { |position| position.first(5) }.sort_by(&:to_s),
          settled: newest_move.nil? || newest_move <= UPSTREAM_CACHE_TTL.ago
        }
      end
      strong_memoize_attr :checkpoint_state

      def data_version
        checkpoint_state[:data_version]
      end

      def evaluate_each
        unique_packages.each_with_object([]) do |pkg, results|
          result = EvaluatePackageService.new(
            project: project, current_user: current_user, operation: 'download', session_id: session_id,
            endpoint: 'evaluate_cache', **pkg
          ).execute
          # break makes the whole call return nil, so the remaining packages are not queried
          break if result.error?

          results << [pkg, result]
        end
      end

      def build_verdict(results)
        findings = results.filter_map do |pkg, result|
          outcome = result.payload[:outcome]
          pkg.merge(outcome: outcome, reason: result.payload[:reason]) unless outcome == :allowed
        end

        {
          outcome: OUTCOME_PRECEDENCE.find { |outcome| findings.any? { |finding| finding[:outcome] == outcome } } ||
            :allowed,
          evaluated: unique_packages.size,
          findings: findings
        }
      end

      def log_evaluation(verdict, duration, cached, miss_reason, store_skipped)
        ::Gitlab::AppJsonLogger.info(
          build_structured_payload_labkit(
            event: 'dependency_firewall_cache_evaluation',
            outcome: verdict[:outcome].to_s,
            packages: verdict[:evaluated],
            evaluation_duration_s: duration.round(6),
            cached: cached,
            miss_reason: miss_reason&.to_s,
            store_skipped: store_skipped&.to_s,
            ::Labkit::Fields::GL_PROJECT_ID => project.id
          )
        )
      end

      def error(reason)
        ServiceResponse.error(message: reason.to_s.humanize, reason: reason)
      end
    end
  end
end
