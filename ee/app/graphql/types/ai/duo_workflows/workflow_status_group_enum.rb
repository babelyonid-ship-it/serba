# frozen_string_literal: true

module Types
  module Ai
    module DuoWorkflows
      class WorkflowStatusGroupEnum < BaseEnum
        graphql_name 'DuoWorkflowStatusGroup'
        description 'The status group of the flow session.'

        DESCRIPTIONS = {
          active: 'Agent is working, or is about to start.',
          paused: 'Session is paused.',
          awaiting_input: 'Session waits for a user to answer or approve.',
          completed: 'Agent answered or completed its work.',
          failed: 'Session ended with an error.',
          canceled: 'Session was stopped before it finished.'
        }.freeze

        ::Ai::DuoWorkflows::Workflow::GROUPED_STATUSES.each do |group, statuses|
          status_values = statuses.map { |status| "`#{status.to_s.upcase}`" }.to_sentence(locale: :en)

          label = statuses.one? ? 'Status' : 'Statuses'

          value group.to_s.upcase, value: group,
            description: "#{DESCRIPTIONS.fetch(group)} #{label}: #{status_values}."
        end
      end
    end
  end
end
