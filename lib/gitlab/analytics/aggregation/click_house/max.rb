# frozen_string_literal: true

module Gitlab
  module Analytics
    module Aggregation
      module ClickHouse
        class Max < MetricDefinition
          def initialize(name, type = :float, expression = nil, **kwargs)
            super
          end

          def identifier
            dotted_name? ? name : :"max_#{name}"
          end

          def to_outer_arel(context)
            aggregate_arel(context, 'max')
          end
        end
      end
    end
  end
end
