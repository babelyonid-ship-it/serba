# frozen_string_literal: true

module Types
  module WorkItems
    module Widgets
      class EscalationStatusInputType < BaseInputObject
        graphql_name 'WorkItemWidgetEscalationStatusInput'

        argument :escalation_status,
          ::Types::IncidentManagement::EscalationStatusEnum,
          required: true,
          description: 'Escalation status of the work item.'
      end
    end
  end
end
