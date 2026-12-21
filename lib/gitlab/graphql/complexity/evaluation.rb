# frozen_string_literal: true

require 'csv'

module Gitlab
  module Graphql
    module Complexity
      # Scores the frontend operations in an operations CSV, the one the GraphQL complexity
      # metric script writes (`gqlmetric operations`), under each rule set, and compares the
      # scores with what the operations cost in production.
      class Evaluation
        REQUIRED_COLUMNS = %w[operation file requests median_duration_ms median_cpu_ms median_complexity].freeze
        TOP_MISPRICED = 10

        Row = Struct.new(:operation, :file, :requests, :median_duration_ms, :median_cpu_ms, :logged_complexity,
          :result, :error, keyword_init: true) do
          # @note Floored once, the way `complexity` is logged.
          def score(rule_set_name)
            result&.scores&.fetch(rule_set_name)&.floor
          end

          def scored?
            result.present?
          end
        end

        def initialize(operations_csv, rule_sets:, root: Rails.root)
          @operations_csv = operations_csv
          @rule_sets = rule_sets
          @root = root
        end

        def rows
          @rows ||= operations.map { |operation| score_operation(operation) }
        end

        def write_csv(path)
          CSV.open(path, 'w') do |csv|
            csv << (%w[operation file requests median_duration_ms median_cpu_ms logged_complexity] +
              @rule_sets.map(&:name) + %w[assignments placeholders page_size_variables error])

            rows.each { |row| csv << csv_row(row) }
          end

          nil
        end

        def summary
          [
            "Scored #{scored.size} of #{rows.size} operations.",
            *failures,
            *live_check,
            *page_size_lines,
            '',
            *correlation_table,
            *@rule_sets.flat_map { |rule_set| mispriced(rule_set) }
          ]
        end

        private

        def operations
          table = CSV.read(@operations_csv, headers: true)
          missing = REQUIRED_COLUMNS - table.headers
          raise ArgumentError, "#{@operations_csv} lacks columns: #{missing.join(', ')}" if missing.any?

          table
        end

        def score_operation(operation)
          row = Row.new(
            operation: operation['operation'],
            file: operation['file'],
            requests: operation['requests'].to_f,
            median_duration_ms: operation['median_duration_ms'].to_f,
            median_cpu_ms: operation['median_cpu_ms'].to_f,
            logged_complexity: operation['median_complexity'].to_f
          )

          row.result = OperationScorer.new(text(row.file), operation_name: row.operation, rule_sets: @rule_sets).execute
          row
        rescue StandardError => e
          row.error = e.is_a?(OperationScorer::Error) ? e.message : "#{e.class}: #{e.message}"
          row
        end

        def text(file)
          definition = Gitlab::Graphql::Queries.find(@root.join(file)).first
          raise OperationScorer::Error, "No query file at #{file}" unless definition

          summary, errors = definition.validate(::GitlabSchema)
          raise OperationScorer::Error, 'Client-only query' if summary == :client_query
          raise OperationScorer::Error, errors.map(&:message).join('; ') if errors.any?

          definition.text
        end

        def csv_row(row)
          result = row.result

          [row.operation, row.file, row.requests.to_i, row.median_duration_ms, row.median_cpu_ms,
            row.logged_complexity.to_i] +
            @rule_sets.map { |rule_set| row.score(rule_set.name) } +
            [result&.assignments, result&.placeholders&.join(';').presence,
              result&.page_size_variables&.map { |name, source| "#{name}:#{source}" }&.join(';').presence, row.error]
        end

        def scored
          @scored ||= rows.select(&:scored?)
        end

        def failures
          rows.reject(&:scored?).map { |row| "  Not scored: #{row.operation} (#{row.file}): #{row.error}" }
        end

        def live_check
          return [] unless @rule_sets.any? { |rule_set| rule_set.name == CurrentRuleSet::NAME }

          differ = scored.reject { |row| row.result.scores[CurrentRuleSet::NAME] == row.result.live_score }

          ["`#{CurrentRuleSet::NAME}` equals GraphQL::Analysis::QueryComplexity on " \
            "#{scored.size - differ.size} of #{scored.size} operations.",
            *differ.map { |row| "  Differs: #{row.operation}" }]
        end

        # @note An unset page size can make a connection cost its maximum page size, which the
        #   frontend may not ask for, so it's worth counting next to the placeholders.
        def page_size_lines
          placeholder = rows_with_page_size('placeholder').map(&:operation)
          unset = scored.count { |row| row.result.unset_page_size }

          ["Page size from a placeholder: #{placeholder.size} operations" \
            "#{" (#{placeholder.join(', ')})" if placeholder.any?}.",
            "Page size left unset, which can mean the maximum: #{unset} operations."]
        end

        def rows_with_page_size(source)
          scored.select { |row| row.result.page_size_variables.value?(source) }
        end

        def correlation_table
          duration = scored.map(&:median_duration_ms)
          cpu = scored.map(&:median_cpu_ms)
          logged = scored.map(&:logged_complexity)
          weights = scored.map(&:requests)

          [
            'Spearman ρ across operations; (w) weights each operation by its requests.',
            '',
            '| Score | Exact vs logged | Within ±10% | ρ vs logged | ρ vs logged (w) | ' \
              'ρ vs duration | ρ vs duration (w) | ρ vs CPU | ρ vs CPU (w) |',
            '|---|---|---|---|---|---|---|---|---|',
            "| logged | | | | | #{rho(logged, duration)} | #{rho(logged, duration, weights)} | " \
              "#{rho(logged, cpu)} | #{rho(logged, cpu, weights)} |",
            *@rule_sets.map do |rule_set|
              scores = scored.map { |row| row.score(rule_set.name) }

              "| #{rule_set.name} v#{rule_set.version} | #{agreement(scores, logged, 0)} | " \
                "#{agreement(scores, logged, 0.1)} | #{rho(scores, logged)} | #{rho(scores, logged, weights)} | " \
                "#{rho(scores, duration)} | #{rho(scores, duration, weights)} | " \
                "#{rho(scores, cpu)} | #{rho(scores, cpu, weights)} |"
            end,
            ''
          ]
        end

        def agreement(scores, logged, tolerance)
          return 'n/a' if scores.empty?

          matching = scores.zip(logged).count { |score, value| (score - value).abs <= tolerance * value }

          format('%d%%', (100.0 * matching / scores.size).round)
        end

        def rho(xs, ys, weights = nil)
          format('%.3f', Spearman.correlation(xs, ys, weights))
        end

        # @note Ranks the gap between an operation's place by duration and its place by score:
        #   underpriced operations run slower than their score ranks them.
        def mispriced(rule_set)
          scores = scored.map { |row| row.score(rule_set.name) }
          ones = Array.new(scored.size, 1.0)
          score_ranks = Spearman.midranks(scores, ones)
          duration_ranks = Spearman.midranks(scored.map(&:median_duration_ms), ones)
          by_gap = scored.each_index.sort_by { |i| score_ranks[i] - duration_ranks[i] }
          underpriced = by_gap.select { |i| duration_ranks[i] > score_ranks[i] }.first(TOP_MISPRICED)
          overpriced = by_gap.select { |i| duration_ranks[i] < score_ranks[i] }.last(TOP_MISPRICED).reverse

          [
            "Most underpriced and overpriced under #{rule_set.name} v#{rule_set.version} " \
              '(duration rank minus score rank, out of ' \
              "#{scored.size}):",
            *mispriced_lines('Underpriced', underpriced, scores, score_ranks, duration_ranks),
            *mispriced_lines('Overpriced', overpriced, scores, score_ranks, duration_ranks),
            ''
          ]
        end

        def mispriced_lines(label, indexes, scores, score_ranks, duration_ranks)
          indexes.map do |i|
            row = scored[i]

            format('  %-11s %+6.1f  %s: score %d, %.1f ms, %d requests', label,
              duration_ranks[i] - score_ranks[i], row.operation, scores[i], row.median_duration_ms, row.requests)
          end
        end
      end
    end
  end
end
