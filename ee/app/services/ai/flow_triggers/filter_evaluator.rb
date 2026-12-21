# frozen_string_literal: true

module Ai
  module FlowTriggers
    class FilterEvaluator
      def initialize(flow_trigger:, hook_scope:, data:)
        @flow_trigger = flow_trigger
        @hook_scope = hook_scope
        @data = data
      end

      def allowed?
        rejection_reason.nil?
      end

      def rejection_reason
        return :stale_factory_trigger if stale_factory_trigger?

        precondition = foundational_flow_precondition
        resolved_filter = merge_filters(base_filter, precondition)
        return if resolved_filter.blank? || ::Gitlab::FilterEvaluator.evaluate(resolved_filter, @data)

        precondition_unmet?(precondition) ? :precondition_not_met : :filter_not_matched
      end

      private

      # @note Runs on every event, so it reads a column of the row and the definition in memory, and runs no query.
      def stale_factory_trigger?
        version = @flow_trigger.factory_definition_version
        return false unless version

        ::Ai::DapFactory::DefinitionState.new(recorded_version: version,
          definition: ::Gitlab::Ai::DapFactory::Definition.current).must_update?
      end

      def base_filter
        @flow_trigger.filter&.dig(@hook_scope.to_s)
      end

      def precondition_unmet?(precondition)
        precondition.present? && !::Gitlab::FilterEvaluator.evaluate(precondition, @data)
      end

      def foundational_flow_precondition
        flow = @flow_trigger.foundational_flow
        return unless flow

        events = Array(flow.triggers) | Array(flow.supported_events)
        return unless events.include?(::Ai::FlowTrigger::EVENT_TYPES[@hook_scope.to_sym])

        @flow_trigger.foundational_flow_precondition
      end

      def merge_filters(base_filter, precondition)
        return base_filter if precondition.blank?
        return precondition if base_filter.blank?

        {
          'match' => 'all',
          'rules' => [
            { 'type' => 'group' }.merge(precondition),
            { 'type' => 'group' }.merge(base_filter)
          ]
        }
      end
    end
  end
end
