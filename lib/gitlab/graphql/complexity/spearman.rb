# frozen_string_literal: true

module Gitlab
  module Graphql
    module Complexity
      # Spearman's rank correlation as the GraphQL complexity metric script computes it
      # (`stats.go` in gitlab-org/quality/api-platform/graphql-complexity-metric), so the
      # numbers compare: weighted mid-ranks for ties, then weighted Pearson on the ranks.
      module Spearman
        # @note Returns NaN when either side has no spread.
        def self.correlation(xs, ys, weights = nil)
          weights ||= Array.new(xs.size, 1.0)

          pearson(midranks(xs, weights), midranks(ys, weights), weights)
        end

        def self.midranks(values, weights)
          ranks = Array.new(values.size)
          below = 0.0

          values.each_index.sort_by { |i| values[i] }.chunk_while { |a, b| values[a] == values[b] }.each do |tied|
            tied_weight = tied.sum { |i| weights[i].to_f }
            tied.each { |i| ranks[i] = below + ((tied_weight + 1) / 2) }
            below += tied_weight
          end

          ranks
        end

        def self.pearson(xs, ys, weights)
          total = mean_x = mean_y = 0.0

          # Plain sums, as in stats.go: Enumerable#sum compensates, which shifts the last digits.
          xs.each_index do |i|
            total += weights[i]
            mean_x += weights[i] * xs[i]
            mean_y += weights[i] * ys[i]
          end

          return Float::NAN if total == 0

          mean_x /= total
          mean_y /= total
          sxy = sxx = syy = 0.0

          xs.each_index do |i|
            dx = xs[i] - mean_x
            dy = ys[i] - mean_y
            sxy += weights[i] * dx * dy
            sxx += weights[i] * dx * dx
            syy += weights[i] * dy * dy
          end

          return Float::NAN if sxx == 0 || syy == 0

          sxy / Math.sqrt(sxx * syy)
        end
        private_class_method :pearson
      end
    end
  end
end
