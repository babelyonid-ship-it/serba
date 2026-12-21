# frozen_string_literal: true

module Types
  module Ai
    module DuoWorkflows
      class WorkflowStatusEnum < BaseEnum
        graphql_name 'DuoWorkflowStatus'
        description 'The status of the workflow.'

        # The API reference is generated from these, so a new status must describe itself here.
        DESCRIPTIONS = {
          created: 'Session is created, and the agent has not started yet.',
          running: 'Agent is working.',
          paused: 'Session is paused, and does not continue until it is resumed.',
          finished: 'Agent completed its work, and the session ended.',
          failed: 'Session ended with an error.',
          stopped: 'Session was stopped before it finished, for example because a user canceled it.',
          input_required: 'Agent waits for a message from a user: the answer to its question, ' \
            'or the next message in a chat.',
          plan_approval_required: 'Agent waits for a user to approve its plan.',
          tool_call_approval_required: 'Agent waits for a user to approve a tool call.',
          idle: 'Agent answered, and the session can be continued. ' \
            'The session did not end, is not waiting for a user, and has no error.'
        }.freeze

        ::Ai::DuoWorkflows::Workflow.state_machine.states.each do |status|
          value status.name.to_s.upcase, value: status.value, description: DESCRIPTIONS.fetch(status.name)
        end
      end
    end
  end
end
