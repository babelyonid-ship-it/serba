# frozen_string_literal: true

module Types
  module Security
    # rubocop:disable Graphql/AuthorizeTypes -- Authorization is done on the Project field
    class ScanEstimateType < BaseObject
      graphql_name 'SecurityScanEstimate'
      description 'Approximate credits for a whole-repository Business Logic scan.'

      authorize_granular_token permissions: :read_security_scan_profiles,
        boundary: :project, boundary_type: :project

      field :effort, GraphQL::Types::String, null: true, experiment: { milestone: '19.8' },
        description: 'Scan effort the estimate is for.'
      field :label, GraphQL::Types::String, null: false, experiment: { milestone: '19.8' },
        description: 'Display text for the estimate.'
      field :max, GraphQL::Types::Int, null: true, experiment: { milestone: '19.8' },
        description: 'Upper end of the observed credit range. Null when not measured.'
      field :min, GraphQL::Types::Int, null: true, experiment: { milestone: '19.8' },
        description: 'Lower end of the observed credit range. Null when not measured.'
      field :model, GraphQL::Types::String, null: true, experiment: { milestone: '19.8' },
        description: 'Reference of the model used for the scan, or `self_hosted` for a self-hosted model. ' \
          'Null when the `bl_security` feature is disabled on a self-managed instance, ' \
          'or when the model definitions are unavailable.'
      field :state, ::Types::Security::ScanEstimateStateEnum, null: false, experiment: { milestone: '19.8' },
        description: 'Whether the credits were measured for the model and effort.'
      field :typical, GraphQL::Types::Int, null: true, experiment: { milestone: '19.8' },
        description: 'Median credits observed. Null when not measured.'
    end
    # rubocop:enable Graphql/AuthorizeTypes
  end
end
