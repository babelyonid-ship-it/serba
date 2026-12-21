# frozen_string_literal: true

require 'gitlab_query_language'

module Analytics
  module Glql
    # The GLQL schema document, as served by `GET /api/v4/glql/schema`.
    #
    # Everything but `display_types` comes from the gitlab_query_language gem.
    class Schema
      # Frozen at every level: the document is memoized and handed out by
      # reference, so a caller reaching into a selection must not be able to
      # change it for everyone else.
      DEEP_FREEZE = ->(type) do
        type['selections']&.each do |selection|
          selection['metrics'].freeze
          selection.freeze
        end
        type['selections']&.freeze
        type.freeze
      end
      private_constant :DEEP_FREEZE

      # `display:` is a frontend concern - the compiler never parses it, and
      # what renders depends on the presenters this version ships. Keeping the
      # list here means a new display type is one MR rather than a gem release.
      #
      # The frontend renders from its own DISPLAY_TYPES in
      # app/assets/javascripts/glql/constants.js; a spec asserts the two agree.
      # A type listed here but not there reaches users as an error in the block.
      #
      # `selections` is every combination of dimensions and metrics the type
      # accepts, so a consumer can tell whether one fits the query it is about
      # to build. Listed rather than given as ranges because the two are not
      # independent: at the dimension maximum a second dimension folds into
      # stacked segments, leaving room for a single metric.
      #
      # Having `selections` at all means the type needs analytics mode, since
      # that is the only mode with dimensions and metrics. The types without it
      # are not restricted to standard mode - nothing in the frontend checks the
      # mode - so no type declares one.
      DISPLAY_TYPES = [
        { 'name' => 'list', 'description' => 'A bulleted list of items.' },
        { 'name' => 'orderedList', 'description' => 'A numbered list of items.' },
        { 'name' => 'table', 'description' => 'One row per item, one column per display field.' },
        { 'name' => 'stat',
          'description' => 'A single aggregate value. The first metric listed is the value to ' \
            'display, subsequent metrics are used to fill placeholders in the description. ' \
            'With one time bucket dimension, the latest bucket is the value and the bucket ' \
            'before it is the previous period, shown as a trend.',
          'selections' => [
            { 'dimensions' => 0, 'metrics' => { 'min' => 1 } },
            { 'dimensions' => 1, 'metrics' => { 'min' => 1 } }
          ] },
        { 'name' => 'columnChart', 'description' => 'Vertical bars, one per dimension value.',
          'selections' => [
            { 'dimensions' => 1, 'metrics' => { 'min' => 1 } },
            { 'dimensions' => 2, 'metrics' => { 'min' => 1, 'max' => 1 } }
          ] },
        { 'name' => 'barChart', 'description' => 'Horizontal bars, one per dimension value.',
          'selections' => [
            { 'dimensions' => 1, 'metrics' => { 'min' => 1 } },
            { 'dimensions' => 2, 'metrics' => { 'min' => 1, 'max' => 1 } }
          ] },
        { 'name' => 'barList',
          'description' => 'Horizontal bars, one per dimension value in descending order, or one ' \
            'per metric in query order when there is no dimension. By default each bar is sized ' \
            'and labeled as a share of the total. With two dimensions, each bar splits into ' \
            'stacked segments, one per value of the second dimension.',
          'selections' => [
            { 'dimensions' => 0, 'metrics' => { 'min' => 1 } },
            { 'dimensions' => 1, 'metrics' => { 'min' => 1, 'max' => 1 } },
            { 'dimensions' => 2, 'metrics' => { 'min' => 1, 'max' => 1 } }
          ] },
        { 'name' => 'lineChart',
          'description' => 'A line over an ordered dimension, typically a date.',
          'selections' => [
            { 'dimensions' => 1, 'metrics' => { 'min' => 1 } }
          ] },
        { 'name' => 'areaChart',
          'description' => 'A filled line over an ordered dimension, typically a date.',
          'selections' => [
            { 'dimensions' => 1, 'metrics' => { 'min' => 1 } },
            { 'dimensions' => 2, 'metrics' => { 'min' => 1, 'max' => 1 } }
          ] },
        { 'name' => 'heatMap',
          'description' => 'A grid of shaded cells, one per pair of dimension values. ' \
            'The first dimension runs along the columns, the second down the rows.',
          'selections' => [
            { 'dimensions' => 2, 'metrics' => { 'min' => 1, 'max' => 1 } }
          ] },
        { 'name' => 'divergingBarChart',
          'description' => 'Two metrics mirrored around a shared category column, each scaled ' \
            'to its own largest bar.',
          'selections' => [
            { 'dimensions' => 1, 'metrics' => { 'min' => 2, 'max' => 2 } }
          ] }
      ].map(&DEEP_FREEZE).freeze

      class << self
        # Frozen because it is memoized and handed out by reference. The gem
        # freezes its half; `merge` returns a fresh hash and `DISPLAY_TYPES` is
        # already frozen.
        #
        # `::Glql` is the gem: a bare `Glql` here resolves to this module.
        def document
          @document ||= build_document.freeze
        end

        private

        def build_document
          schema = ::Glql.schema
          sources = schema['sources'].map { |source| describe_source(source) }

          schema.merge('sources' => sources.freeze, 'display_types' => DISPLAY_TYPES)
        end

        # @note The aggregation GraphQL types are EE-only, so in FOSS every lookup
        #   misses and the gem's entries pass through unchanged. Paths are relative to
        #   the group or project, which mount the same engines.
        def describe_source(source)
          config = ::Glql.engine_config[source['name']]
          group = ::GitlabSchema.get_type('Group')
          node = config && field_type(group, *config['field'].split('.'), 'aggregated', 'nodes')
          return source unless node

          modes = source['modes'].map { |mode| mode['metrics'] ? describe_mode(mode, config, node) : mode }

          source.merge('modes' => modes.freeze).freeze
        end

        def describe_mode(mode, config, node)
          mode.merge(
            'dimensions' => describe_entries(mode['dimensions'], config['dimensions']) do |field|
              graphql_field(node, 'dimensions', field['field'])
            end,
            'metrics' => describe_entries(mode['metrics'], config['metrics']) do |field|
              graphql_field(node, *field.values_at('field', 'leaf').compact)
            end
          ).freeze
        end

        def describe_entries(entries, config)
          entries.map do |entry|
            field = config[entry['name']]
            graphql_description = field && yield(field)&.description
            next entry unless graphql_description

            sentences = [graphql_description, fixed_arguments(field['arguments'])].compact
            description = sentences.map { |s| s.end_with?('.') ? s : "#{s}." }.join(' ')

            entry.merge('description' => description.freeze).freeze
          end.freeze
        end

        def fixed_arguments(arguments)
          return if arguments.blank?

          "For this metric, #{arguments.map { |name, value| "`#{name}` is always `#{value}`" }.join(' and ')}"
        end

        def graphql_field(type, *path, name)
          field_type(type, *path)&.get_field(name)
        end

        def field_type(type, *path)
          path.reduce(type) do |scope, name|
            field = scope.get_field(name)
            break unless field

            field.type.unwrap
          end
        end
      end
    end
  end
end
