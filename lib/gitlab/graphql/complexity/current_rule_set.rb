# frozen_string_literal: true

module Gitlab
  module Graphql
    module Complexity
      # Today's rules: each field's own `complexity`, exactly as
      # GraphQL::Analysis::QueryComplexity computes it, truncation included.
      class CurrentRuleSet
        NAME = 'current'
        VERSION = 1

        def name
          NAME
        end

        def version
          VERSION
        end

        def field_cost(scope, child_complexity)
          scope.field_definition.calculate_complexity(
            query: scope.query, nodes: scope.nodes, child_complexity: child_complexity
          )
        end
      end
    end
  end
end
