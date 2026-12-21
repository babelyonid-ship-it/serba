# frozen_string_literal: true

module Gitlab
  module Analytics
    module Aggregation
      module ClickHouse
        class MetricDefinition < PartDefinition
          include ParameterizedDefinition

          def initialize(*args, **kwargs)
            super
            @secondary_expression = kwargs[:if]
          end

          def to_inner_arel(context)
            expression ? expression.call(expression_params(context)) : context[:scope][source_column]
          end

          # @note Grouped so an `OR` in the condition stays intact when subclasses join it with other conditions.
          def secondary_arel(context)
            condition = secondary_expression&.call(expression_params(context))
            Arel::Nodes::Grouping.new(condition) if condition
          end

          def to_outer_arel(context)
            Arel::Table.new(context[:inner_query_name])[context.fetch(:local_alias, name)]
          end

          def requires_window?
            false
          end

          private

          def aggregate_arel(context, function_name)
            inner_table = Arel::Table.new(context[:inner_query_name])
            inner_column = inner_table[context.fetch(:local_alias, name)]
            secondary_alias = context[:local_secondary_alias]
            return Arel::Nodes::NamedFunction.new(function_name, [inner_column]) unless secondary_alias

            Arel::Nodes::NamedFunction.new("#{function_name}If", [inner_column, inner_table[secondary_alias].eq(1)])
          end

          def supports_dotted_identifier?
            true
          end

          def expression_params(context)
            return {} unless parameterized?

            context[name].expression_params
          end
        end
      end
    end
  end
end
