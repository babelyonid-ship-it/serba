# frozen_string_literal: true

module Gitlab
  # The egress_limit gitway counts a repository's fetches against: the monthly Git egress limit of the plan of the
  # repository's top-level namespace.
  module GitEgressLimit
    class << self
      # @note Returns nil when the plan has no limit. mode is a PlanLimits.git_egress_limit_modes name.
      # @note gitway keeps one total per the token's root_namespace_id and period, so the limit is the repository's
      #   top-level namespace's, not the caller's. period is the UTC month the token is issued in, so a token issued
      #   just before a month ends keeps counting against that month until it expires.
      def for_project(project)
        limits = project.root_namespace.actual_limits
        # limit_for returns nil for a limit of 0.
        limit_bytes = limits.limit_for(:git_egress_bytes_per_month)
        return unless limit_bytes

        {
          limit_bytes: limit_bytes,
          mode: limits.git_egress_limit_mode,
          period: Time.current.utc.strftime('%Y-%m')
        }
      end

      # @note Workhorse and gitlab-shell send call metadata to gitway's gRPC proxy, which never sees a token, on
      #   upload-pack. They build it only from Rails' response, never from the Git client's request, so it's only as
      #   trusted as the Gitaly token, and gitway treats a missing key as no limit.
      def call_metadata(project)
        return {} unless project

        root_namespace = project.root_namespace
        # The actor is the root namespace, so a percentage rollout never splits the one total gitway keeps for it.
        return {} unless Feature.enabled?(:git_egress_hard_limit, root_namespace)

        limit = for_project(project)
        return {} unless limit

        {
          'gitlab-egress-root-namespace-id' => root_namespace.id.to_s,
          'gitlab-egress-limit-bytes' => limit[:limit_bytes].to_s,
          'gitlab-egress-mode' => limit[:mode].to_s,
          'gitlab-egress-period' => limit[:period]
        }
      end
    end
  end
end
