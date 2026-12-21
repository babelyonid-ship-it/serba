# frozen_string_literal: true

module Gitlab
  module Graphql
    module Complexity
      # Scores a query under the shadow rule set and returns the fields to log next to today's
      # score. It is only logged: today's score, the limits and which queries are rejected
      # don't depend on it.
      class ShadowScore
        # Enough decimals to keep every fraction a rule set adds, and few enough to drop float
        # noise, such as 100 * 0.29 = 28.999999999999996, before the score is compared with a limit.
        PRECISION = 6

        # Also scores each rule set in :future mode, which GraphQL::Analysis::MaxQueryComplexity
        # enforces limits in, whatever the schema's mode.
        class Walk < Calculator
          def result
            @rule_sets.to_h { |rule_set| [rule_set.name, [score(rule_set), score(rule_set, mode: :future)]] }
          end
        end

        def initialize(rule_set = RuleSets::SHADOW)
          @analyzer = Walk.analyzer([rule_set])
          @rule_set_name = rule_set.name
          @version = "#{rule_set.name}.v#{rule_set.version}"

          freeze
        end

        # @note Walks the query on its own, so that a timeout here can't stop today's analysis.
        #   A walk that times out logs only the version and the duration.
        def log_fields(query)
          started_at = ::Gitlab::Metrics::System.monotonic_time
          scores, = GraphQL::Analysis.analyze_query(query, [@analyzer])
          fields = { Labkit::Fields::GRAPHQL_COMPLEXITY_SHADOW_VERSION => @version }

          if scores.is_a?(Hash)
            score, enforced_score = scores.fetch(@rule_set_name).map { |value| value.round(PRECISION).to_f }
            fields[Labkit::Fields::GRAPHQL_COMPLEXITY_SHADOW] = score
            # The score today's limit would check under these rules, compared strictly as it does.
            # It differs from the logged score in rare queries, such as one with a negative `first`.
            if query.max_complexity
              fields[Labkit::Fields::GRAPHQL_COMPLEXITY_SHADOW_EXCEEDS_LIMIT] = enforced_score > query.max_complexity
            end
          end

          duration = ::Gitlab::Metrics::System.monotonic_time - started_at
          fields[Labkit::Fields::GRAPHQL_COMPLEXITY_SHADOW_DURATION_S] = duration
          fields
        end
      end
    end
  end
end
