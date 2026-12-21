# frozen_string_literal: true

module Ai
  module DuoWorkflows
    # The workspace agents a session's latest CI run received in DUO_WORKFLOW_AGENTS ('[]' when the agents are off).
    # StartWorkflowService leaves it out when Duo Workflow Service pulls them. ResumeWorkflowService carries it over,
    # and adds it when the previous run had none and Duo Workflow Service does not pull them.
    class WorkloadAgents
      VARIABLE = 'DUO_WORKFLOW_AGENTS'

      def initialize(workflow)
        @workflow = workflow
      end

      # Nil when GitLab didn't send the run any agents: a session that runs in the Duo CLI, a run that
      # Ai::FlowTriggers::RunService started, or a run whose Duo Workflow Service pulls them.
      def list
        value = first_build&.yaml_variables&.find { |variable| variable[:key].to_s == VARIABLE }&.dig(:value)
        return if value.nil?

        agents = ::Gitlab::Json::SafeParser.parse(value)
        agents if agents.is_a?(Array)
      rescue JSON::ParserError
        nil
      end

      private

      attr_reader :workflow

      def first_build
        workflow.last_workload&.pipeline&.builds&.order(:id)&.first
      end
    end
  end
end
