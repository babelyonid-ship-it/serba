# frozen_string_literal: true

module Gitlab
  module Analytics
    module Aggregation
      module ClickHouse
        class Mean < MetricDefinition
          def initialize(name, type = :float, expression = nil, **kwargs)
            super
          end

          def identifier
            dotted_name? ? name : :"mean_#{name}"
          end

          def to_outer_arel(context)
            aggregate_arel(context, 'avg')
          end
        end
      end
    end
  end
end
