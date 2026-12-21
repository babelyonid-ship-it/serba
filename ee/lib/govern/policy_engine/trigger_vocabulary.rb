# frozen_string_literal: true

module Govern
  module PolicyEngine
    # The triggers the serving policy source knows. policy-platform refuses a
    # list filter on any trigger outside its own vocabulary.
    module TriggerVocabulary
      def self.current
        return ::Govern::PolicyPlatform::Vocabulary::Triggers if ::Govern::PolicyPlatform.serving?

        ::Gitlab::PolicyStore::Triggers
      end

      def self.known?(trigger)
        current::TYPES.include?(trigger)
      end

      def self.gate?(trigger)
        current.gate?(trigger)
      end
    end
  end
end
