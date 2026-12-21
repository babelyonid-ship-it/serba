# frozen_string_literal: true

module Types
  module SecurityOrchestration # rubocop:disable Gitlab/BoundedContexts -- Existing module
    # rubocop: disable Graphql/AuthorizeTypes -- Authorized by the parent SecurityPolicyLimitsType
    class ScanExecutionPolicyLimitsType < BaseObject
      graphql_name 'ScanExecutionPolicyLimits'
      description 'Limits that apply to scan execution policies.'

      authorize_granular_token parent_authorizes: :read_security_policy

      field :max_allowed, GraphQL::Types::Int,
        null: false,
        description: 'Maximum number of policies of the type that a security policy configuration can hold.'

      field :max_active_reached, GraphQL::Types::Boolean,
        null: false,
        description: 'Indicates whether the number of enabled policies of the type has reached `maxAllowed`.'

      field :max_actions, GraphQL::Types::Int,
        null: false,
        description: 'Maximum number of actions in one scan execution policy. `0` means no limit.'

      field :max_schedules, GraphQL::Types::Int,
        null: false,
        description: 'Maximum number of schedule rules in one scan execution policy. `0` means no limit.'
    end
    # rubocop: enable Graphql/AuthorizeTypes
  end
end
