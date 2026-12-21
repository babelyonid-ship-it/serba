# frozen_string_literal: true

module Types
  module SecurityOrchestration # rubocop:disable Gitlab/BoundedContexts -- Existing module
    # rubocop: disable Graphql/AuthorizeTypes -- Authorized by the parent SecurityPolicyLimitsType
    class SecurityPolicyTypeLimitsType < BaseObject
      graphql_name 'SecurityPolicyTypeLimits'
      description 'Limits that apply to security policies of one type.'

      authorize_granular_token parent_authorizes: :read_security_policy

      field :max_allowed, GraphQL::Types::Int,
        null: false,
        description: 'Maximum number of policies of the type that a security policy configuration can hold.'

      field :max_active_reached, GraphQL::Types::Boolean,
        null: false,
        description: 'Indicates whether the number of enabled policies of the type has reached `maxAllowed`.'
    end
    # rubocop: enable Graphql/AuthorizeTypes
  end
end
