# frozen_string_literal: true

module Gitlab
  module Ai
    module DapFactory
      # Reads nothing itself: where the configuration comes from, and when the triggers are applied, are the
      # caller's (ADR 007).
      class TriggerBuilder
        # `flow` is the project's choice for the Stage, an AI Catalog item ID or a foundational flow reference, or
        # else a Definition::Flow.
        Trigger = Data.define(:factory_key, :factory_stage, :flow, :description, :event_types, :filter,
          :status_on_finish, :ready_merge_requests_on_finish)

        def initialize(definition:, configuration:, entry_work_item_type_ids:)
          @definition = definition
          @configuration = configuration
          @entry_work_item_type_ids = entry_work_item_type_ids
        end

        def build
          definition.triggers.filter_map { |trigger| build_trigger(trigger) if trigger.built_for?(configuration) }
        end

        private

        attr_reader :definition, :configuration, :entry_work_item_type_ids

        def build_trigger(trigger)
          status_on_finish, ready = on_finish(trigger)

          Trigger.new(
            factory_key: trigger.key,
            factory_stage: trigger.needed_stage,
            flow: flow(trigger.flow),
            description: trigger.description,
            event_types: trigger.event_types.map { |event| ::Ai::FlowTrigger::EVENT_TYPES.fetch(event.to_sym) },
            filter: substitute(trigger.filter),
            status_on_finish: status_on_finish,
            ready_merge_requests_on_finish: ready
          )
        end

        def flow(reference)
          placeholder?(reference) ? resolve(reference) : definition.flow(reference)
        end

        def on_finish(trigger)
          return [nil, false] unless trigger.on_finish

          stage = configuration.stage(trigger.stage)
          return [nil, false] if stage.checkpoint?

          target = if trigger.on_finish.next_stage?
                     configuration.next_enabled_stage_after(stage.key)
                   else
                     configuration.stage(trigger.on_finish.stage)
                   end

          [target&.status, resolve(trigger.on_finish.merge_requests_ready) == true]
        end

        def substitute(value)
          case value
          when Hash then value.transform_values { |nested| substitute(nested) }
          when Array then value.flat_map { |nested| splice(nested) }
          else resolve(value)
          end
        end

        # @note A list placeholder, such as entry_work_item_type_ids, is spliced into the list it is in.
        def splice(value)
          resolved = substitute(value)
          placeholder?(value) && resolved.is_a?(Array) ? resolved : [resolved]
        end

        def placeholder?(value)
          value.is_a?(String) && value.match?(Definition::PLACEHOLDER)
        end

        def resolve(value)
          return value unless placeholder?(value)

          placeholder_value(value.match(Definition::PLACEHOLDER)[:name])
        end

        def placeholder_value(name)
          return entry_work_item_type_ids if name == 'entry_work_item_type_ids'

          scope, key, setting = name.split('.')
          return configuration.status(key) if scope == 'status'

          stage = configuration.stage(key)
          # The definition allows only these two Stage settings as placeholders.
          return stage.mark_merge_requests_ready unless setting == 'flow'

          stage.flow || definition.default_flow_for(key)
        end
      end
    end
  end
end
