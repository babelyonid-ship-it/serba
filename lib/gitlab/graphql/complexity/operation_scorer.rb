# frozen_string_literal: true

module Gitlab
  module Graphql
    module Complexity
      # Scores one frontend operation offline with the arguments it sends (literals, defaults,
      # placeholders for required variables) and Apollo's `__typename` fields. Its score is the
      # highest across the true/false assignments of its `@include`/`@skip` variables.
      class OperationScorer
        Error = Class.new(StandardError)

        # `scores` are unrounded, by rule set name. `live_score` is what
        # GraphQL::Analysis::QueryComplexity gives the same query, as a check.
        Result = Struct.new(:scores, :live_score, :assignments, :placeholders, :page_size_variables,
          :unset_page_size, keyword_init: true)

        DIRECTIVES = %w[include skip].freeze
        PAGE_SIZE_ARGUMENTS = %w[first last].freeze
        SCALAR_PLACEHOLDERS = {
          'Int' => 20,
          'Float' => 1.0,
          'Boolean' => false,
          'Time' => '2020-01-01T00:00:00Z',
          'ISO8601DateTime' => '2020-01-01T00:00:00Z',
          'Date' => '2020-01-01',
          'ISO8601Date' => '2020-01-01',
          'JSON' => {}.freeze
        }.freeze
        GLOBAL_ID_EXAMPLE = %r{"(gid://gitlab/[\w:]+/1)"}

        def initialize(text, operation_name:, rule_sets:, schema: ::GitlabSchema)
          @text = text
          @operation_name = operation_name
          @rule_sets = rule_sets
          @schema = schema
        end

        # @raise [Error] when the operation is missing, invalid, or fails analysis
        def execute
          live_scores, scores = assignments.map { |assignment| score(variables.merge(assignment)) }.transpose

          Result.new(
            scores: @rule_sets.to_h { |rule_set| [rule_set.name, scores.map { |s| s[rule_set.name] }.max] },
            live_score: live_scores.max,
            assignments: scores.size,
            placeholders: placeholders,
            page_size_variables: page_size_variables,
            unset_page_size: unset_page_size?
          )
        end

        private

        def score(variables)
          query = GraphQL::Query.new(@schema, document: document, operation_name: operation.name, variables: variables)
          raise Error, query.static_errors.map(&:message).join('; ') unless query.valid?

          live, scores = GraphQL::Analysis.analyze_query(
            query, [GraphQL::Analysis::QueryComplexity, Calculator.analyzer(@rule_sets)]
          )
          raise Error, "Analysis failed: #{Array.wrap(live).map(&:message).join('; ')}" unless live.is_a?(Numeric)

          [live, scores]
        end

        def document
          @document ||= Gitlab::Graphql::Queries::ApolloTypename.add_to(GraphQL.parse(@text))
        end

        def operation
          @operation ||= document.definitions
            .grep(GraphQL::Language::Nodes::OperationDefinition)
            .find { |definition| definition.name == @operation_name } ||
            raise(Error, "No operation named #{@operation_name}")
        end

        def assignments
          directive_variables.reduce([{}]) do |acc, name|
            acc.flat_map { |assignment| [assignment.merge(name => true), assignment.merge(name => false)] }
          end
        end

        # @note graphql-ruby rejects some enum defaults when it applies them itself (for
        #   example `[TITLE, DESCRIPTION]`), so pass every declared default explicitly.
        def variables
          @variables ||= operation.variables.each_with_object({}) do |definition, variables|
            next if directive_variables.include?(definition.name)

            if !definition.default_value.nil?
              variables[definition.name] = ast_value(definition.default_value)
            elsif definition.type.is_a?(GraphQL::Language::Nodes::NonNullType)
              variables[definition.name] = placeholder(definition.type)
            end
          end
        end

        def placeholders
          operation.variables.filter_map do |definition|
            definition.name if variables.key?(definition.name) && definition.default_value.nil?
          end
        end

        # @note Values are `default`, `placeholder` or `unset`, so the report can say which
        #   operations were scored with a made-up page size.
        def page_size_variables
          page_size = page_size_variable_names
          defined = operation.variables.select { |definition| page_size.include?(definition.name) }

          defined.to_h { |definition| [definition.name, value_source(definition)] }
        end

        def value_source(definition)
          return 'unset' if variables[definition.name].nil?
          return 'default' unless definition.default_value.nil?

          'placeholder'
        end

        # @note A connection costs its maximum page size when neither `first` nor `last` has a
        #   value, so only a field left that way by an unset variable counts.
        def unset_page_size?
          page_size_values.any? do |values|
            values.any?(GraphQL::Language::Nodes::VariableIdentifier) && values.all? { |value| page_size(value).nil? }
          end
        end

        def directive_variables
          @directive_variables ||= each_node.flat_map(&:directives)
            .select { |directive| DIRECTIVES.include?(directive.name) }
            .flat_map { |directive| directive.arguments.map(&:value) }
            .grep(GraphQL::Language::Nodes::VariableIdentifier).map(&:name).uniq
        end

        def page_size_variable_names
          page_size_values.flatten.grep(GraphQL::Language::Nodes::VariableIdentifier).map(&:name).uniq
        end

        def page_size_values
          @page_size_values ||= each_node.grep(GraphQL::Language::Nodes::Field).filter_map do |field|
            field.arguments.select { |argument| PAGE_SIZE_ARGUMENTS.include?(argument.name) }.map(&:value).presence
          end
        end

        def page_size(value)
          value.is_a?(GraphQL::Language::Nodes::VariableIdentifier) ? variables[value.name] : ast_value(value)
        end

        def each_node
          @each_node ||= document.definitions.flat_map { |definition| with_descendants(definition) }
        end

        def with_descendants(node)
          return [node] unless node.respond_to?(:selections)

          [node] + node.selections.flat_map { |child| with_descendants(child) }
        end

        def ast_value(value)
          case value
          when GraphQL::Language::Nodes::Enum then value.name
          when GraphQL::Language::Nodes::NullValue then nil
          when GraphQL::Language::Nodes::InputObject
            value.arguments.to_h { |argument| [argument.name, ast_value(argument.value)] }
          when Array then value.map { |item| ast_value(item) }
          else value
          end
        end

        def placeholder(type_node)
          case type_node
          when GraphQL::Language::Nodes::NonNullType then placeholder(type_node.of_type)
          when GraphQL::Language::Nodes::ListType then [placeholder(type_node.of_type)]
          else type_placeholder(@schema.get_type(type_node.name) || raise(Error, "Unknown type #{type_node.name}"))
          end
        end

        def type_placeholder(type)
          return type_placeholder(type.of_type) if type.non_null?
          return [type_placeholder(type.of_type)] if type.list?

          case type.kind.name
          when 'ENUM' then type.values.each_key.first
          when 'INPUT_OBJECT' then input_object_placeholder(type)
          else scalar_placeholder(type)
          end
        end

        def input_object_placeholder(type)
          type.arguments.each_with_object({}) do |(name, argument), values|
            next unless argument.type.non_null? && !argument.default_value?

            values[name] = type_placeholder(argument.type)
          end
        end

        def scalar_placeholder(type)
          type.description.to_s[GLOBAL_ID_EXAMPLE, 1] || SCALAR_PLACEHOLDERS.fetch(type.graphql_name, '1')
        end
      end
    end
  end
end
