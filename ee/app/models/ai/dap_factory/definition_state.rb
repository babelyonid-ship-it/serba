# frozen_string_literal: true

module Ai
  module DapFactory
    # Which version of the factory definition the triggers of one enabled factory were built from, compared with the
    # current one (ADR 008). `recorded_version` is the oldest version of its triggers, or nil when it has built none.
    # While `must_update?` is true, the factory's triggers are off until Update builds them with the current definition.
    class DefinitionState
      attr_reader :recorded_version

      def self.for(factory_consumer, definition: ::Gitlab::Ai::DapFactory::Definition.current)
        versions = ::Ai::FlowTrigger.oldest_factory_definition_versions([factory_consumer.id])

        new(recorded_version: versions[factory_consumer.id], definition: definition)
      end

      def initialize(recorded_version:, definition:)
        @recorded_version = recorded_version
        @definition = definition
      end

      def current_version
        definition.version
      end

      def minimum_version
        definition.minimum_version
      end

      def update_available?
        built? && recorded_version < current_version
      end

      def must_update?
        built? && recorded_version < minimum_version
      end

      private

      attr_reader :definition

      def built?
        !recorded_version.nil?
      end
    end
  end
end
