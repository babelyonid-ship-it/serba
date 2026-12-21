# frozen_string_literal: true

module Ci
  module Inputs
    ##
    # This is a common abstraction for all input types
    class BaseInput
      include Gitlab::Utils::StrongMemoize

      def self.matches?(spec)
        spec.is_a?(Hash) && spec[:type] == type_name
      end

      # Human readable type used in error messages
      def self.type_name
        raise NotImplementedError
      end

      attr_reader :errors, :name, :spec

      def initialize(name:, spec:, interpolate_defaults: false)
        @name = name
        @errors = []
        @interpolate_defaults = interpolate_defaults

        # Treat minimal spec definition (nil) as a valid hash:
        #   spec:
        #     inputs:
        #       website:
        spec_hash = spec || {}
        @spec = spec_hash.is_a?(Hash) ? spec_hash.with_indifferent_access : spec_hash
      end

      def validate_param!(param, all_params = {})
        param = normalized_param(param)

        error('required value has not been provided') if required? && param.nil?
        return if errors.present?

        # An interpolated default depends on other inputs, so only validate it when it is used.
        if !required? && (param.nil? || !interpolatable?(unresolved_default(all_params)))
          default_value = resolved_default(all_params)
          run_validations(default_value, all_params, default: true) unless default_value.nil?
        end

        run_validations(param, all_params) unless param.nil?
      end

      def actual_value(param, all_params = {})
        param = normalized_param(param)

        if param.nil?
          coerced_value(resolved_default(all_params))
        else
          coerced_value(param)
        end
      end

      def type
        self.class.type_name
      end

      # An input specification without a default value is required.
      # For example:
      # ```yaml
      # spec:
      #   inputs:
      #     website:
      # ```
      # For rules-based inputs, check if any rule provides a default value (this functionality is under a feature
      # flag).
      def required?
        !default_value_present?
      end

      def default_value_present?
        spec.key?(:default) || has_default_through_rules?
      end

      def default
        spec[:default]
      end

      def options
        spec[:options]
      end

      def description
        spec[:description]
      end

      def regex
        return unless regex_provided?

        spec[:regex]
      end

      def rules
        return unless spec.key?(:rules)

        spec[:rules]&.map { |rule| rule.is_a?(Hash) ? rule.with_indifferent_access : rule }
      end

      # Names of the other inputs this input reads before it can be resolved. Callers resolve inputs
      # in dependency order so that those values are already available.
      def dependencies
        (condition_input_names + interpolated_input_names).uniq
      end

      def interpolates_default?
        @interpolate_defaults && interpolated_input_names.any?
      end

      def uses_default?(param)
        normalized_param(param).nil?
      end

      private

      # `Statement#input_names` swallows parse errors and returns `[]`, so a malformed condition
      # contributes no dependencies rather than raising here.
      def condition_input_names
        Array.wrap(rules).grep(Hash).flat_map do |rule|
          condition = rule[RulesEvaluator::RULE_EXPRESSION_KEY]
          condition ? RulesEvaluator::RULE_EXPRESSION_STATEMENT.new(condition).input_names.map(&:to_s) : []
        end
      end

      # Inputs interpolated into the default, directly or through the default a rule provides.
      def interpolated_input_names
        rule_defaults = Array.wrap(rules).grep(Hash).filter_map { |rule| rule[:default] }

        [default, *rule_defaults].flat_map do |value|
          ::Gitlab::Ci::Config::Interpolation::Template.input_names(value)
        end
      end

      def normalized_param(param)
        return if param.is_a?(String) && param.empty? && rules

        param
      end

      def resolved_options(current_inputs = {})
        return options unless rules

        rules_evaluator(current_inputs).resolved_options || options
      end

      def resolved_default(current_inputs = {})
        interpolate_default(unresolved_default(current_inputs), current_inputs)
      end

      def unresolved_default(current_inputs)
        return default unless rules

        resolved = rules_evaluator(current_inputs).resolved_default
        resolved.nil? ? default : resolved
      end

      def interpolate_default(value, current_inputs)
        return value unless interpolatable?(value)

        interpolator = DefaultInterpolator.new(value, current_inputs)

        strong_memoize_with(:interpolate_default, value, interpolator.inputs) do
          interpolator.interpolated_value.tap { interpolator.errors.each { |message| error(message) } }
        end
      end

      # @note Only defaults that read another input are interpolated, so other expressions such as
      #   `$[[ component.version ]]` stay as-is, the same as with the flag disabled.
      def interpolatable?(value)
        @interpolate_defaults && ::Gitlab::Ci::Config::Interpolation::Template.input_names(value).any?
      end

      def rules_evaluator(current_inputs)
        strong_memoize_with(:rules_evaluator, current_inputs) do
          RulesEvaluator.new(rules, current_inputs)
        end
      end

      def has_default_through_rules?
        return false unless spec.key?(:rules) && spec[:rules].is_a?(Array)

        spec[:rules].any? do |rule|
          next false unless rule.is_a?(Hash)

          rule.key?(:default)
        end
      end

      def run_validations(value, all_params = {}, default: false)
        value = coerced_value(value)

        validate_type(value, default)
        validate_options(value, all_params)
        validate_regex(value, default)
      end

      # Type validations are done separately for different input types.
      def validate_type(_value, _default)
        raise NotImplementedError
      end

      # Options are validated by subclasses that support them (StringInput, NumberInput, ArrayInput).
      def validate_options(_value, _all_params = {})
        return unless options

        error('Options can only be used with string, number, and array inputs')
      end

      # Regex can be only be a StringInput and is validated accordingly.
      def validate_regex(_value, _default)
        return unless regex_provided?

        error('RegEx validation can only be used with string inputs')
      end

      def regex_provided?
        spec.key?(:regex)
      end

      def error(message)
        @errors.push("`#{name}` input: #{message}")
      end

      def coerced_value(value)
        strong_memoize_with(:coerced_value, value) do
          next if value.nil?

          Gitlab::Json.parse(value)
        rescue JSON::ParserError
          value
        end
      end
    end
  end
end
