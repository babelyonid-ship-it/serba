# frozen_string_literal: true

module Gitlab
  module Graphql
    module Complexity
      # A candidate set of rules. It prices fields the way today's rules do, but keeps
      # fractions, which `Types::BaseField#field_resolver_complexity` truncates, and lets
      # `field_costs` change a field's own cost without editing the field. A `field_costs` key
      # names the type a field is selected on, as in `used_fields`. `truncate` exists only to
      # check this class against {CurrentRuleSet}.
      class RuleSet
        attr_reader :name, :version, :field_costs

        def initialize(name:, version:, field_costs: {}, truncate: false)
          @name = name
          @version = version
          @field_costs = field_costs.freeze
          @truncate = truncate

          freeze
        end

        def field_cost(scope, child_complexity)
          field = scope.field_definition
          own_cost = field_costs[field_key(scope)] unless field_costs.empty?

          if field.is_a?(::Types::BaseField) && field.complexity.is_a?(Proc)
            resolver_field_cost(scope, child_complexity, own_cost)
          elsif own_cost
            own_cost + child_complexity
          else
            field.calculate_complexity(query: scope.query, nodes: scope.nodes, child_complexity: child_complexity)
          end
        end

        private

        # @note Mirrors `Types::BaseField#field_resolver_complexity`, in the same order of
        #   operations so that `truncate: true` gives the same Float rounding.
        def resolver_field_cost(scope, child_complexity, own_cost)
          field = scope.field_definition
          arguments = scope.query.arguments_for(scope.nodes.first, field)
          return child_complexity unless arguments.respond_to?(:keyword_arguments)

          args = arguments.keyword_arguments
          resolver = field.resolver
          cost = child_complexity

          if own_cost
            cost += own_cost
          else
            cost += number(resolver.try(:resolver_complexity, args, child_complexity: child_complexity))
            cost += number(resolver.try(:selection_complexity, args, lookahead(scope)))
            cost += 1 if field.calls_gitaly?
          end

          cost += cost * connection_multiplier(field, scope.query.context, args)
          @truncate ? cost.to_i : cost
        end

        # @note Mirrors `Types::BaseField#connection_complexity_multiplier`.
        def connection_multiplier(field, context, args)
          resolver = field.resolver
          return 0 if !field.connection? && !resolver.try(:calculate_ext_conn_complexity)

          page_size = field.max_page_size || context.schema.default_max_page_size
          limit = [args[:first], args[:last], page_size].compact.min
          limit * resolver.try(:complexity_multiplier, args).to_f
        end

        def lookahead(scope)
          field = scope.field_definition

          GraphQL::Execution::Lookahead.new(
            query: scope.query, field: field, ast_nodes: scope.nodes, owner_type: field.owner
          )
        end

        def field_key(scope)
          "#{scope.parent_type.graphql_name}.#{scope.field_definition.graphql_name}"
        end

        def number(value)
          @truncate ? value.to_i : value.to_f
        end
      end
    end
  end
end
