# frozen_string_literal: true

module Types
  module WorkItems
    module Widgets
      class EscalationPolicyInputType < BaseInputObject
        graphql_name 'WorkItemWidgetEscalationPolicyInput'

        argument :escalation_policy_id,
          ::Types::GlobalIDType[::IncidentManagement::EscalationPolicy],
          required: false,
          description: 'Global ID of the escalation policy to assign to the work item. ' \
            'Policy will be removed if set to null.'
      end
    end
  end
end
