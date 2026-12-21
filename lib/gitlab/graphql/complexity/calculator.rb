# frozen_string_literal: true

module Gitlab
  module Graphql
    module Complexity
      # Scores a query under one or more rule sets in a single walk. It builds the same
      # tree as GraphQL::Analysis::QueryComplexity and reuses its merge logic, but asks a
      # rule set for each field's cost, so it can run next to the live analyzer.
      #
      # @example
      #   live, scores = GraphQL::Analysis.analyze_query(
      #     query, [GraphQL::Analysis::QueryComplexity, Calculator.analyzer(RuleSets.all)]
      #   )
      #   scores # => { 'current' => 12.4, 'example' => 15.6 }
      class Calculator < GraphQL::Analysis::QueryComplexity
        # Stands in for an analyzer class, which GraphQL::Analysis.analyze_query instantiates
        # with the query alone.
        Analyzer = Struct.new(:calculator, :rule_sets) do
          def new(query)
            calculator.new(query, rule_sets)
          end
        end

        class Scope < GraphQL::Analysis::QueryComplexity::ScopedTypeComplexity
          attr_reader :parent_type

          def initialize(calculator, parent_type, field_definition, query, response_path)
            super(parent_type, field_definition, query, response_path)

            @calculator = calculator
          end

          def own_complexity(child_complexity)
            @calculator.rule_set.field_cost(self, child_complexity)
          end
        end

        attr_reader :rule_set

        def self.analyzer(rule_sets)
          Analyzer.new(self, rule_sets.dup.freeze).freeze
        end

        def initialize(query, rule_sets)
          super(query)

          @rule_sets = rule_sets
        end

        def result
          @rule_sets.to_h { |rule_set| [rule_set.name, score(rule_set)] }
        end

        # @note Copy of the superclass method, except that it builds a {Scope} and leaves out
        #   the fragment-definition check, which graphql-ruby 2.6 never sets.
        def on_enter_field(node, _parent, visitor)
          return if visitor.skipping?
          return if @skip_introspection_fields && visitor.field_definition.introspection?

          parent_type = visitor.parent_type_definition
          field_key = node.alias || node.name
          scopes_stack = @complexities_on_type_by_query[visitor.query] ||=
            [Scope.new(self, nil, nil, query, visitor.response_path)]
          scope = scopes_stack.last[parent_type][field_key] ||=
            Scope.new(self, parent_type, visitor.field_definition, visitor.query, visitor.response_path)
          scope.nodes.push(node)
          scopes_stack.push(scope)
        end

        private

        # @note The gem calls Scope#own_complexity with only the child's cost, so the scope
        #   reads the rule set being scored from here.
        def score(rule_set, mode: cost_calculation_mode)
          @rule_set = rule_set
          max_possible_complexity(mode: mode)
        ensure
          @rule_set = nil
        end

        def cost_calculation_mode
          subject.schema.complexity_cost_calculation_mode_for(subject.context) == :future ? :future : :legacy
        end
      end
    end
  end
end
