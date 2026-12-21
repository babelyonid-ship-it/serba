# frozen_string_literal: true

module Types
  module Govern
    class PolicyLifecycleStateFilterEnum < BaseEnum
      graphql_name 'GovernPolicyLifecycleStateFilter'
      description 'Lifecycle states to list Policy Store policies by.'

      ::Gitlab::PolicyStore::Ports::PolicyRepository::LIFECYCLE_STATES.each do |lifecycle_state|
        value lifecycle_state.upcase,
          value: lifecycle_state,
          description: "Only `#{lifecycle_state}` policies."
      end

      value ::Security::SecurityOrchestrationPolicies::PolicyStore::ListService::ALL_LIFECYCLE_STATES.upcase,
        value: ::Security::SecurityOrchestrationPolicies::PolicyStore::ListService::ALL_LIFECYCLE_STATES,
        description: 'Policies in every lifecycle state.'
    end
  end
end
