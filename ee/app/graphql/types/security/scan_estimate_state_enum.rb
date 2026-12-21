# frozen_string_literal: true

module Types
  module Security
    class ScanEstimateStateEnum < BaseEnum
      graphql_name 'SecurityScanEstimateState'
      description 'Whether credits were measured for a Business Logic scan estimate.'

      value 'RANGE', value: :range, description: 'Credits were measured for the model and effort.'
      value 'NOT_MEASURED', value: :not_measured,
        description: 'Credits were not measured for the model or effort.'
    end
  end
end
