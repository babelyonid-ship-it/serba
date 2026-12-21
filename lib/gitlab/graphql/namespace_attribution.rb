# frozen_string_literal: true

module Gitlab
  module Graphql
    class NamespaceAttribution
      NAMESPACE_FIELDS = %w[project group namespace].freeze
      NEUTRAL_FIELDS = %w[__typename].freeze
      FULL_PATH_ARGUMENT = 'fullPath'
      # A project can be one level below the deepest group, and its path can end in a period.
      PATH_SEGMENT = ::Gitlab::PathRegex::PROJECT_PATH_FORMAT_REGEX
      FULL_PATH_REGEX = %r{\A(#{PATH_SEGMENT}/){,#{::Namespace::NUMBER_OF_ANCESTORS_ALLOWED + 1}}#{PATH_SEGMENT}\z}
      MAX_TOKENS = 2_000
      TOO_LARGE_MESSAGE = 'This query is too large to execute.'
      MAX_FULL_PATHS = 10
      NOT_INSPECTED_REASONS = %i[too_many_tokens root_fragment parse_error].freeze

      # `queries` holds the result of each query of the request, in order. The request is attributed
      # when any of them names a namespace; `reason` then is nil, otherwise the first reason of a query
      # that was not inspected (NOT_INSPECTED_REASONS), or else the reason of the first query.
      Result = Data.define(:full_paths, :reason, :token_count, :queries) do
        def initialize(full_paths:, reason:, token_count:, queries: [])
          super
        end

        def self.unattributable(reason, token_count = 0)
          new(full_paths: [], reason: reason, token_count: token_count)
        end

        def attributed?
          reason.nil?
        end
      end

      def initialize(params)
        @params = params
      end

      def execute
        queries = queries_param
        return unattributable(:invalid_params) unless queries

        texts = queries.map { |query| GraphQL::Language.escape_single_quoted_newlines(query['query']) }
        return unattributable(:query_too_large) if texts.sum(&:size) > max_query_size

        attribution = combined_attribution(queries, texts)
        return attribution unless attribution.attributed?
        return attribution if attribution.full_paths.size <= MAX_FULL_PATHS

        unattributable(:too_many_full_paths, attribution.token_count)
      end

      private

      attr_reader :params

      def queries_param
        return unless params.is_a?(Hash)

        queries = multiplex? ? params['_json'] : [params]
        queries if queries.any? && queries.all? { |query| valid_query?(query) }
      end

      def multiplex?
        params['_json'].is_a?(Array)
      end

      def valid_query?(query)
        query.is_a?(Hash) && query['query'].is_a?(String) && query['query'].valid_encoding?
      end

      def max_query_size
        controller = ::GraphqlController
        return controller::MAX_QUERY_SIZE if multiplex?

        extended = controller::EXTENDED_QUERY_SIZE_ALLOWLIST.include?(params['operationName'].to_s)
        extended ? controller::EXTENDED_MAX_QUERY_SIZE : controller::MAX_QUERY_SIZE
      end

      def combined_attribution(queries, texts)
        token_count = 0

        results = queries.zip(texts).map do |query, text|
          result = if token_count >= MAX_TOKENS
                     unattributable(:too_many_tokens)
                   else
                     query_attribution(query, text, MAX_TOKENS - token_count)
                   end

          token_count += result.token_count
          result
        end

        full_paths = results.flat_map(&:full_paths).uniq(&:downcase)
        # A query that was not inspected may name a namespace, so its reason beats the reasons of the others.
        reasons = results.map(&:reason)
        reason = (reasons & NOT_INSPECTED_REASONS).first || reasons.first if full_paths.empty?

        Result.new(full_paths: full_paths, reason: reason, token_count: token_count, queries: results)
      end

      def query_attribution(query, text, max_tokens)
        parser = GraphQL::Language::Parser.new(text, max_tokens: max_tokens)
        operation = operation(parse(parser), query['operationName'])
        token_count = parser.tokens_count
        return unattributable(:no_operation, token_count) unless operation
        return unattributable(:not_a_query, token_count) unless operation.operation_type == 'query'

        variables = variables(variables_param(query))
        return unattributable(:invalid_variables, token_count) unless variables

        root_fields_attribution(operation, variables, token_count)
      rescue GraphQL::ParseError => e
        # The parser does not say how many tokens it read before a syntax error, so the query uses the rest of
        # the budget. Otherwise the later queries of a batch could lex as many tokens again.
        unattributable(e.message == TOO_LARGE_MESSAGE ? :too_many_tokens : :parse_error, max_tokens)
      end

      def root_fields_attribution(operation, variables, token_count)
        root_fields = operation.selections.reject { |selection| neutral_field?(selection) }
                        .map { |selection| root_field(selection, operation, variables) }
        # A fragment can name a namespace that the query then reads without it being attributed.
        return unattributable(:root_fragment, token_count) if root_fields.any? { |_, reason| reason == :root_fragment }

        full_paths = root_fields.filter_map(&:first).uniq(&:downcase)
        reason = root_fields.filter_map(&:last).first || :no_namespace if full_paths.empty?

        Result.new(full_paths: full_paths, reason: reason, token_count: token_count)
      end

      def parse(parser)
        parser.parse
      # graphql 2.6.10 raises TypeError when max_tokens is reached before the first token of the
      # query, for example in leading comments.
      rescue TypeError
        raise GraphQL::ParseError.new(TOO_LARGE_MESSAGE, nil, nil, nil)
      end

      def operation(document, name)
        operations = document.definitions.grep(GraphQL::Language::Nodes::OperationDefinition)
        return operations.find { |operation| operation.name == name } unless name.nil?

        operations.first if operations.one?
      end

      def variables_param(query)
        variables = query['variables']
        return variables unless multiplex?

        variables if variables.is_a?(Hash)
      end

      def variables(param)
        ::Gitlab::Graphql::Variables.new(param).to_h
      rescue ::Gitlab::Graphql::Variables::Invalid
        nil
      end

      def neutral_field?(selection)
        selection.is_a?(GraphQL::Language::Nodes::Field) && NEUTRAL_FIELDS.include?(selection.name)
      end

      def root_field(selection, operation, variables)
        return [nil, :root_fragment] unless selection.is_a?(GraphQL::Language::Nodes::Field)
        return [nil, :unsupported_root_field] unless NAMESPACE_FIELDS.include?(selection.name)

        full_path = full_path(selection, operation, variables)
        return [nil, :unresolved_full_path] unless full_path
        return [nil, :invalid_full_path] unless valid_full_path?(full_path)

        [full_path, nil]
      end

      def full_path(field, operation, variables)
        value = field.arguments.find { |argument| argument.name == FULL_PATH_ARGUMENT }&.value
        value = variable_value(value, operation, variables) if value.is_a?(GraphQL::Language::Nodes::VariableIdentifier)

        value if value.is_a?(String) && value.valid_encoding? && value.present?
      end

      def variable_value(identifier, operation, variables)
        return variables[identifier.name] if variables.key?(identifier.name)

        operation.variables.find { |definition| definition.name == identifier.name }&.default_value
      end

      def valid_full_path?(full_path)
        full_path.bytesize <= ::Gitlab::RateLimit::TargetNamespace::MAX_TARGET_BYTES &&
          FULL_PATH_REGEX.match?(full_path)
      end

      def unattributable(reason, token_count = 0)
        Result.unattributable(reason, token_count)
      end
    end
  end
end
