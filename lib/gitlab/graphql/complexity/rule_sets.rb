# frozen_string_literal: true

module Gitlab
  module Graphql
    module Complexity
      module RuleSets
        UnknownRuleSetError = Class.new(ArgumentError)

        CURRENT = CurrentRuleSet.new

        # Today's rules without truncation, and no overrides. It isolates what keeping fractions
        # alone changes, so candidates can be compared with it.
        FRACTIONAL = RuleSet.new(name: 'fractional', version: 1)

        # Only shows how a rule set overrides a field. It is not a proposed rule.
        EXAMPLE = RuleSet.new(
          name: 'example',
          version: 1,
          field_costs: { 'Project.mergeRequests' => 10 }
        )

        # Logged next to today's score for every query. Bump its version, or point it at another
        # rule set, with every change to the rules, so each version can be compared with today's.
        SHADOW = FRACTIONAL

        def self.all
          [CURRENT, FRACTIONAL, EXAMPLE]
        end

        # @raise [UnknownRuleSetError]
        def self.find(name)
          all.find { |rule_set| rule_set.name == name } ||
            raise(UnknownRuleSetError, "Unknown complexity rule set '#{name}'. Known: #{all.map(&:name).join(', ')}")
        end
      end
    end
  end
end
