# frozen_string_literal: true

module Ai
  module Catalog
    module Concerns
      module FlowDefinitionToolExtractor
        extend ActiveSupport::Concern

        private

        def extract_tools_from_flow_definition(definition)
          return [] unless definition

          Array(definition['components']).flat_map do |component|
            tool_names = Array(component['toolset']).map do |entry|
              entry.is_a?(Hash) ? entry.each_key.first : entry
            end

            tool_names.concat(selector_tool_names(component['tools']))
            tool_names << component['tool_name'] if component['tool_name']

            tool_names
          end.compact
        end

        def selector_tool_names(selectors)
          Array(selectors).flat_map do |selector|
            names = Array(selector['name'])
            selector['server'] == 'gitlab' ? names : names.map { |name| "#{selector['server']}_#{name}" }
          end
        end
      end
    end
  end
end
