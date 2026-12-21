# frozen_string_literal: true

module Gitlab
  module Metrics
    # Plain counters (not gitlab_sli_*) for Dependency Firewall evaluation outcomes. The SLI boot hook is
    # reused only to create their series at zero. See https://gitlab.com/gitlab-org/gitlab/-/work_items/646362.
    module DependencyFirewallSlis
      include Gitlab::Metrics::SliConfig

      puma_enabled!

      EVALUATIONS_COUNTER = :gitlab_dependency_firewall_evaluations_total
      CACHE_EVALUATIONS_COUNTER = :gitlab_dependency_firewall_cache_evaluations_total
      VERDICTS = %w[allowed warned blocked].freeze
      OUTCOMES = [*VERDICTS, 'failed'].freeze
      ENDPOINTS = %w[evaluate evaluate_cache].freeze

      class << self
        # @note Creates every label set at zero, because increase() can't see a series that first appears at 1.
        def initialize_slis!
          ecosystems.product(OUTCOMES, ENDPOINTS).each do |ecosystem, outcome, endpoint|
            evaluations_counter.increment({ ecosystem: ecosystem, outcome: outcome, endpoint: endpoint }, 0)
          end

          VERDICTS.product(%w[true false]).each do |outcome, cached|
            cache_evaluations_counter.increment({ outcome: outcome, cached: cached }, 0)
          end
        end

        def record_evaluation(ecosystem:, outcome:, endpoint:)
          evaluations_counter.increment(ecosystem: ecosystem.to_s, outcome: outcome.to_s, endpoint: endpoint.to_s)
        end

        def record_cache_evaluation(outcome:, cached:)
          cache_evaluations_counter.increment(outcome: outcome.to_s, cached: cached.to_s)
        end

        private

        def evaluations_counter
          Gitlab::Metrics.counter(EVALUATIONS_COUNTER,
            'Dependency Firewall package evaluations, by ecosystem, outcome and the endpoint that requested them')
        end

        def cache_evaluations_counter
          Gitlab::Metrics.counter(CACHE_EVALUATIONS_COUNTER,
            'Dependency Firewall checks of packages restored from the CI cache, by verdict and whether it was reused')
        end

        def ecosystems
          ::Security::DependencyFirewall::EvaluatePackageService::ECOSYSTEMS
        end
      end
    end
  end
end
