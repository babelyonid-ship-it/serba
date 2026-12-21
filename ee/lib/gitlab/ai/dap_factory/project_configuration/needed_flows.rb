# frozen_string_literal: true

module Gitlab
  module Ai
    module DapFactory
      class ProjectConfiguration
        # The flows a Software Factory runs: the flows the file picks, and the definition flows of the triggers that
        # would be built.
        class NeededFlows
          # `kind` is :picked, :default (the Stage's default flow, which the file could replace) or :fixed (a trigger
          # flow the file cannot change, such as Relay).
          Flow = Data.define(:flow, :stage, :kind) do
            def picked?
              kind == :picked
            end

            def pickable?
              kind != :fixed
            end

            def custom?
              flow.is_a?(Integer)
            end

            def path
              picked? ? "stages.#{stage}.flow" : "stages.#{stage}"
            end
          end

          def initialize(configuration, definition)
            @configuration = configuration
            @definition = definition
          end

          def to_a
            picked_flows + definition_flows.uniq { |needed| [needed.flow, needed.stage] }
          end

          private

          attr_reader :configuration, :definition

          def picked_flows
            configuration.stages.select { |stage| stage.runs_flow? && stage.flow }.map do |stage|
              Flow.new(flow: stage.flow, stage: stage.key, kind: :picked)
            end
          end

          def definition_flows
            definition.triggers.filter_map { |trigger| trigger_flow(trigger) if trigger.built_for?(configuration) }
          end

          # @note The definition allows a placeholder flow only for the trigger's own Stage.
          def trigger_flow(trigger)
            return fixed_flow(trigger) unless placeholder(trigger.flow)
            return if configuration.stage(trigger.stage).flow

            Flow.new(flow: definition.default_flow_for(trigger.stage), stage: trigger.stage, kind: :default)
          end

          def fixed_flow(trigger)
            Flow.new(flow: definition.flow(trigger.flow), stage: trigger.needed_stage, kind: :fixed)
          end

          def placeholder(value)
            value.match(Definition::PLACEHOLDER)&.[](:name)
          end
        end
      end
    end
  end
end
