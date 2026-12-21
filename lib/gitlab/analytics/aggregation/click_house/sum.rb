# frozen_string_literal: true

module Gitlab
  module Analytics
    module Aggregation
      module ClickHouse
        class Sum < MetricDefinition
          def initialize(name, type = :float, expression = nil, **kwargs)
            super
          end

          def identifier
            dotted_name? ? name : :"#{name}_sum"
          end

          def to_outer_arel(context)
            aggregate_arel(context, 'sum')
          end
        end
      end
    end
  end
end
