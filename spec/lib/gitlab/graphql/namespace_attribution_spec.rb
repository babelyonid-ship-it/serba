# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::Graphql::NamespaceAttribution, feature_category: :api do
  using RSpec::Parameterized::TableSyntax

  describe '#execute' do
    def attribute(params)
      described_class.new(params).execute
    end

    def query(text, variables: nil, operation_name: nil)
      { 'query' => text, 'variables' => variables, 'operationName' => operation_name }.compact
    end

    def batch(*queries)
      { '_json' => queries }
    end

    it 'attributes each namespace root field to its full path', :aggregate_failures do
      expect(attribute(query('{ project(fullPath: "group/project") { id } }')))
        .to have_attributes(attributed?: true, reason: nil, full_paths: ['group/project'])
      expect(attribute(query('{ group(fullPath: "group") { id } }')).full_paths).to eq(['group'])
      expect(attribute(query('{ namespace(fullPath: "user") { id } }')).full_paths).to eq(['user'])
    end

    it 'combines aliased root fields, drops repeated full paths in any case, and ignores __typename' do
      result = attribute(query(<<~GRAPHQL))
        {
          a: project(fullPath: "group/project") { id }
          b: project(fullPath: "group/project") { name }
          c: project(fullPath: "Group/Project") { id }
          group(fullPath: "group") { id }
          __typename
        }
      GRAPHQL

      expect(result.full_paths).to eq(%w[group/project group])
    end

    it 'reads a full path from a variable, a JSON-encoded variable, or a default value', :aggregate_failures do
      text = 'query($path: ID = "default/path") { project(fullPath: $path) { id } }'

      expect(attribute(query(text, variables: { 'path' => 'from/hash' })).full_paths).to eq(['from/hash'])
      expect(attribute(query(text, variables: '{"path":"from/json"}')).full_paths).to eq(['from/json'])
      expect(attribute(query(text)).full_paths).to eq(['default/path'])
    end

    it 'does not fall back to the default value of a variable that is null' do
      text = 'query($path: ID = "default/path") { project(fullPath: $path) { id } }'

      expect(attribute(query(text, variables: { 'path' => nil })).reason).to eq(:unresolved_full_path)
    end

    it 'attributes a project below the deepest group and a project path that ends in a period',
      :aggregate_failures do
      deepest_group = Array.new(Namespace::NUMBER_OF_ANCESTORS_ALLOWED + 1, 'g').join('/')

      expect(attribute(query("{ project(fullPath: \"#{deepest_group}/p\") { id } }")).full_paths)
        .to eq(["#{deepest_group}/p"])
      expect(attribute(query('{ project(fullPath: "group/project.") { id } }')).full_paths).to eq(['group/project.'])
      expect(attribute(query("{ project(fullPath: \"#{deepest_group}/g/p\") { id } }")).reason)
        .to eq(:invalid_full_path)
    end

    it 'counts the tokens of a query it cannot attribute' do
      expect(attribute(query('{ currentUser { id } }'))).to have_attributes(reason: :unsupported_root_field,
        token_count: 6)
    end

    it 'attributes the operation that operationName names' do
      text = 'query A { project(fullPath: "a/a") { id } } query B { group(fullPath: "b") { id } }'

      expect(attribute(query(text, operation_name: 'B')).full_paths).to eq(['b'])
    end

    it 'combines the namespaces of a batch and counts the tokens of every query' do
      params = batch(query('{ project(fullPath: "a/a") { id } }'), query('{ group(fullPath: "b") { id } }'))

      expect(attribute(params)).to have_attributes(full_paths: %w[a/a b], token_count: 22)
    end

    it 'attributes a batch in _json rather than the query next to it, as the controller runs the batch' do
      params = batch(query('{ group(fullPath: "b") { id } }')).merge(query('{ group(fullPath: "a") { id } }'))

      expect(attribute(params).full_paths).to eq(['b'])
    end

    it 'reads the variables of a batched query only when they are an object, as the controller does',
      :aggregate_failures do
      text = 'query($path: ID = "default/path") { project(fullPath: $path) { id } }'

      expect(attribute(batch(query(text, variables: '{"path":"from/json"}'))).full_paths).to eq(['default/path'])
      expect(attribute(batch(query(text, variables: { 'path' => 'from/hash' }))).full_paths).to eq(['from/hash'])
    end

    context 'with a request it cannot attribute' do
      where(:params, :reason) do
        nil | :invalid_params
        'query' | :invalid_params
        [{ 'query' => '{ group(fullPath: "a") { id } }' }] | :invalid_params
        { '_json' => [] } | :invalid_params
        { 'query' => 1 } | :invalid_params
        { '_json' => [{ 'query' => '{ group(fullPath: "a") { id } }' }, 'query'] } | :invalid_params
        { 'query' => '{ project(' } | :parse_error
        { 'query' => 'query A { group(fullPath: "a") { id } } query B { __typename }' } | :no_operation
        { 'query' => '{ group(fullPath: "a") { id } }', 'operationName' => 'Other' } | :no_operation
        { 'query' => 'query A { group(fullPath: "a") { id } }', 'operationName' => '' } | :no_operation
        { 'query' => 'mutation { createIssue(input: {}) { errors } }' } | :not_a_query
        { 'query' => '{ currentUser { id } }' } | :unsupported_root_field
        { 'query' => '{ ...F } fragment F on Query { group(fullPath: "a") { id } }' } | :root_fragment
        { 'query' => '{ ... on Query { group(fullPath: "a") { id } } }' } | :root_fragment
        { 'query' => '{ group { id } }' } | :unresolved_full_path
        { 'query' => '{ group(fullPath: "") { id } }' } | :unresolved_full_path
        { 'query' => '{ group(fullPath: 1) { id } }' } | :unresolved_full_path
        { 'query' => 'query($p: ID!) { group(fullPath: $p) { id } }' } | :unresolved_full_path
        { 'query' => '{ group(fullPath: $p) { id } }' } | :unresolved_full_path
        { 'query' => '{ group(fullPath: "/a") { id } }' } | :invalid_full_path
        { 'query' => '{ group(fullPath: "a\u0000b") { id } }' } | :invalid_full_path
        { 'query' => '{ group(fullPath: $p) { id } }', 'variables' => '{' } | :invalid_variables
        { 'query' => '{ __typename }' } | :no_namespace
        { '_json' => [{ 'query' => '{ currentUser { id } }' }, { 'query' => '{ __typename }' }] } |
          :unsupported_root_field
      end

      with_them do
        it 'names the reason and no full paths' do
          expect(attribute(params)).to have_attributes(attributed?: false, reason: reason, full_paths: [])
        end
      end
    end

    context 'with a request that has queries that name no namespace' do
      it 'attributes the namespaces of a query that also has a root field that names none', :aggregate_failures do
        text = '{ group(fullPath: "a") { id } currentUser { id } group(fullPath: "/b") { id } }'

        expect(attribute(query(text))).to have_attributes(attributed?: true, reason: nil, full_paths: ['a'])
      end

      it 'does not attribute a query that has a root fragment, which can name a namespace', :aggregate_failures do
        text = '{ group(fullPath: "a") { id } ...F } fragment F on Query { group(fullPath: "c") { id } }'

        expect(attribute(query(text)))
          .to have_attributes(attributed?: false, reason: :root_fragment, full_paths: [], token_count: be > 0)
        expect(attribute(batch(query(text), query('{ group(fullPath: "b") { id } }'))))
          .to have_attributes(attributed?: true, full_paths: ['b'])
      end

      it 'gives the full paths and the reason of each query of a batch', :aggregate_failures do
        params = batch(query('{ a: group(fullPath: "a") { id } b: group(fullPath: "A") { id } }'),
          query('{ currentUser { id } }'), query('{ group(fullPath: "A") { id } project(fullPath: "b/c") { id } }'))

        result = attribute(params)

        expect(result).to have_attributes(attributed?: true, reason: nil, full_paths: %w[a b/c])
        expect(result.queries.map { |query| [query.full_paths, query.reason] })
          .to eq([[['a'], nil], [[], :unsupported_root_field], [%w[A b/c], nil]])
      end

      it 'gives the reason of the first query when no query names a namespace', :aggregate_failures do
        result = attribute(batch(query('{ currentUser { id } }'), query('{ __typename }')))

        expect(result).to have_attributes(attributed?: false, reason: :unsupported_root_field, full_paths: [])
        expect(result.queries.map(&:reason)).to eq(%i[unsupported_root_field no_namespace])
      end

      where(:text, :reason) do
        '{ project('                             | :parse_error
        '{ project(fullPath: "a") { id } ...F }' | :root_fragment
      end

      with_them do
        it 'gives the reason of a query that was not inspected over the reason of the query before it' do
          result = attribute(batch(query('{ currentUser { id } }'), query(text)))

          expect(result).to have_attributes(attributed?: false, reason: reason, full_paths: [])
        end
      end

      it 'gives the reason of the first field that names no namespace' do
        expect(attribute(query('{ currentUser { id } group(fullPath: "/b") { id } }')).reason)
          .to eq(:unsupported_root_field)
      end

      it 'gives no queries for a request it cannot read as queries' do
        expect(attribute(nil).queries).to eq([])
      end
    end

    it 'does not attribute a query or a full path that is not valid UTF-8', :aggregate_failures do
      invalid = (+"a/\xFF").force_encoding(Encoding::UTF_8)
      text = 'query($path: ID!) { project(fullPath: $path) { id } }'

      expect(attribute(query("{ group(fullPath: \"#{invalid}\") { id } }")).reason).to eq(:invalid_params)
      expect(attribute(query(text, variables: { 'path' => invalid })).reason).to eq(:unresolved_full_path)
    end

    it 'does not look up a full path longer than any route' do
      expect(attribute(query("{ group(fullPath: \"#{'a' * 256}\") { id } }")).reason).to eq(:invalid_full_path)
    end

    context 'with the query size limits of GraphqlController' do
      before do
        stub_const('GraphqlController::MAX_QUERY_SIZE', 40)
        stub_const('GraphqlController::EXTENDED_MAX_QUERY_SIZE', 60)
      end

      it 'parses a query at the limit' do
        expect(attribute(query('{ group(fullPath: "a") { id } }'.ljust(40))).full_paths).to eq(['a'])
      end

      it 'measures the query after escaping its newlines, as the controller does' do
        expect(attribute(query("{ group(fullPath: \"a\nb\") { id } }".ljust(40))).reason).to eq(:query_too_large)
      end

      it 'allows only an allowlisted operation the extended limit', :aggregate_failures do
        text = 'query workItemById { group(fullPath: "a") { id } }'

        expect(attribute(query(text, operation_name: 'workItemById')).full_paths).to eq(['a'])
        expect(attribute(query(text)).reason).to eq(:query_too_large)
        expect(attribute(batch(query(text, operation_name: 'workItemById'))).reason).to eq(:query_too_large)
        expect(attribute(batch(query(text)).merge('operationName' => 'workItemById')).reason)
          .to eq(:query_too_large)
      end

      it 'does not parse a batch over the limit, counting every query' do
        expect(GraphQL::Language::Parser).not_to receive(:new)

        params = batch(query('{ group(fullPath: "a") { id } }'), query('{ group(fullPath: "b") { id } }'))

        expect(attribute(params).reason).to eq(:query_too_large)
      end
    end

    context 'with a token limit' do
      before do
        stub_const("#{described_class}::MAX_TOKENS", 11)
      end

      it 'attributes a request at the limit' do
        expect(attribute(query('{ group(fullPath: "a") { id } }')))
          .to have_attributes(full_paths: ['a'], token_count: 11)
      end

      it 'stops parsing once the queries of a batch together reach the limit', :aggregate_failures do
        params = batch(query('{ group(fullPath: "a") { id } }'), query('{ group(fullPath: "b") { id } }'))

        result = attribute(params)

        expect(result).to have_attributes(attributed?: true, full_paths: ['a'], token_count: 11)
        expect(result.queries.map(&:reason)).to eq([nil, :too_many_tokens])
      end

      it 'charges a query with a syntax error the rest of the token budget', :aggregate_failures do
        params = batch(query('{ group(fullPath: "a") { id }'), query('{ __typename }'))

        result = attribute(params)

        expect(result).to have_attributes(attributed?: false, reason: :parse_error, token_count: 11)
        expect(result.queries.map(&:reason)).to eq(%i[parse_error too_many_tokens])
      end

      it 'does not parse a query once the queries before it used all the tokens' do
        expect(GraphQL::Language::Parser).to receive(:new).once.and_call_original

        attribute(batch(query('{ group(fullPath: "a") { id } }'), query('{ group(fullPath: "b") { id } }')))
      end

      it 'gives each query of a batch only the tokens that the queries before it left', :aggregate_failures do
        params = batch(query('{ __typename }'), query('{ group(fullPath: "a") { id } }'))

        result = attribute(params)

        expect(result).to have_attributes(attributed?: false, reason: :too_many_tokens, token_count: 11)
        expect(result.queries.map(&:reason)).to eq(%i[no_namespace too_many_tokens])
      end

      it 'does not attribute a query whose comments alone pass the limit' do
        text = "#{"# comment\n" * 11}{ group(fullPath: \"a\") { id } }"

        expect(attribute(query(text))).to have_attributes(reason: :too_many_tokens, token_count: 11)
      end
    end

    context 'with a full path limit' do
      before do
        stub_const("#{described_class}::MAX_FULL_PATHS", 1)
      end

      it 'attributes a request at the limit, counting paths that differ only in case once' do
        expect(attribute(query('{ a: group(fullPath: "a") { id } b: group(fullPath: "A") { id } }')).full_paths)
          .to eq(['a'])
      end

      it 'does not attribute a request over the limit, also when it is the queries of a batch together',
        :aggregate_failures do
        expect(attribute(query('{ a: group(fullPath: "a") { id } b: group(fullPath: "b") { id } }')).reason)
          .to eq(:too_many_full_paths)
        expect(attribute(batch(query('{ group(fullPath: "a") { id } }'), query('{ group(fullPath: "b") { id } }'))))
          .to have_attributes(reason: :too_many_full_paths, queries: [])
      end
    end
  end
end
