# frozen_string_literal: true

module Types
  module Ci
    module Catalog
      module ComponentInputs
        def inputs
          ::Ci::Inputs::Builder
            .new(object.ordered_inputs.with_indifferent_access)
            .all_inputs
            .map { |input| input_hash(input) }
        end

        private

        def input_hash(input)
          {
            name: input.name,
            required?: input.required?,
            default: input.default,
            options: (input.options if input.options.is_a?(Array)),
            description: input.description,
            regex: input.regex,
            type: input.type,
            rules: rules_for(input)
          }
        end

        def rules_for(input)
          rules = input.spec['rules']
          return unless rules.is_a?(Array)

          rules.filter_map do |rule|
            next unless rule.is_a?(Hash)

            rule['options'].is_a?(Array) ? rule : rule.except('options')
          end
        end
      end
    end
  end
end
