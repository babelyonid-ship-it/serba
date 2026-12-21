# frozen_string_literal: true

module GlqlSchemaHelpers
  def without_glql_descriptions(document)
    sources = document['sources'].map do |source|
      modes = source['modes'].map do |mode|
        mode.merge(mode.slice('dimensions', 'metrics').transform_values do |entries|
          entries.map { |entry| entry.except('description') }
        end)
      end

      source.merge('modes' => modes)
    end

    document.merge('sources' => sources)
  end
end
