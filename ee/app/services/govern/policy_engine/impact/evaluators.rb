# frozen_string_literal: true

module Govern
  module PolicyEngine
    module Impact
      # Picks the evaluator for a saved policy's rule set. Every rule kind the host can analyse
      # without the engine registers here; a rule set that mixes kinds, uses one with no
      # evaluator, or has no compiled violation details, has no host-side answer and yields nil.
      module Evaluators
        TYPE_KEY = 'type'

        def self.for(policy)
          return if unsupported_reason(policy.rules) || policy.violation_details.blank?

          evaluator_class(rule_types(policy.rules).first).from_violation_details(policy.violation_details)
        end

        # @note Returns a code the API exposes; nil when an evaluator serves the set.
        def self.unsupported_reason(rules)
          types = rule_types(rules)

          return :mixed_rule_types if types.size > 1
          return :unsupported_rule_type unless evaluator_class(types.first)

          nil
        end

        def self.rule_types(rules)
          rules.map { |rule| rule.is_a?(Hash) ? rule[TYPE_KEY] : nil }.uniq
        end
        private_class_method :rule_types

        # @todo Choose the engine's dry run by trigger family, so custom Rego and mixed
        #   rule sets on settings triggers are analysed too,
        #   https://gitlab.com/gitlab-org/gitlab/-/work_items/642801
        def self.evaluator_class(type)
          Settings if type == ::Gitlab::PolicyStore::Rules::SETTING_VALIDATION
        end
        private_class_method :evaluator_class
      end
    end
  end
end
