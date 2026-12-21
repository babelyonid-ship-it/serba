# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::Graphql::Complexity::Calculator, feature_category: :api do
  using RSpec::Parameterized::TableSyntax

  let(:current) { Gitlab::Graphql::Complexity::RuleSets::CURRENT }
  let(:truncated) { Gitlab::Graphql::Complexity::RuleSet.new(name: 'truncated', version: 0, truncate: true) }
  let(:fractional) { Gitlab::Graphql::Complexity::RuleSet.new(name: 'fractional', version: 0) }

  def analyze(text, variables, rule_sets)
    document = Gitlab::Graphql::Queries::ApolloTypename.add_to(GraphQL.parse(text))
    query = GraphQL::Query.new(GitlabSchema, document: document, variables: variables)

    GraphQL::Analysis.analyze_query(query, [GraphQL::Analysis::QueryComplexity, described_class.analyzer(rule_sets)])
  end

  describe '.analyzer' do
    it 'stands in for an analyzer class', :aggregate_failures do
      analyzer = described_class.analyzer([current])
      query = GraphQL::Query.new(GitlabSchema, 'query { currentUser { id } }')

      expect(analyzer).to be_frozen
      expect(analyzer.new(query)).to be_a(described_class)
    end
  end

  describe '#result' do
    directive_query = <<~GRAPHQL
      query($on: Boolean!) { project(fullPath: "a/b") { id issues(first: 2) @include(if: $on) { count } } }
    GRAPHQL

    where(:case_name, :text, :variables) do
      [
        ['scalar fields', 'query { currentUser { id username } }', {}],
        ['two root fields', 'query { currentUser { id } project(fullPath: "a/b") { id } }', {}],
        ['resolver connection', <<~GRAPHQL, {}],
          query { project(fullPath: "a/b") { mergeRequests(first: 5) { nodes { id title } } } }
        GRAPHQL
        ['search and sort', <<~GRAPHQL, {}],
          query { project(fullPath: "a/b") { issues(search: "x", sort: CREATED_DESC, first: 10) { nodes { id } } } }
        GRAPHQL
        ['iids', 'query { project(fullPath: "a/b") { issues(iids: ["1", "2"]) { nodes { id } } } }', {}],
        ['Gitaly fields', <<~GRAPHQL, {}],
          query { project(fullPath: "a/b") { repository { rootRef blobs(paths: ["a"]) { nodes { path } } } } }
        GRAPHQL
        ['abstract type', <<~GRAPHQL, {}],
          query {
            currentUser { todos(first: 3) { nodes { target { ... on Issue { title } ... on MergeRequest { title } } } } }
          }
        GRAPHQL
        ['fragment spread', <<~GRAPHQL, {}],
          query { project(fullPath: "a/b") { ...P } }
          fragment P on Project { id issues(first: 2) { count } }
        GRAPHQL
        ['aliases', <<~GRAPHQL, {}],
          query { project(fullPath: "a/b") { a: issues(state: opened, first: 2) { count } b: issues { count } } }
        GRAPHQL
        ['@include on', directive_query, { 'on' => true }],
        ['@include off', directive_query, { 'on' => false }],
        ['mutation', <<~GRAPHQL, {}]
          mutation { awardEmojiAdd(input: { awardableId: "gid://gitlab/Issue/1", name: "thumbsup" }) { errors } }
        GRAPHQL
      ]
    end

    with_them do
      it 'equals GraphQL::Analysis::QueryComplexity under today\'s rules, truncation included', :aggregate_failures do
        live, scores = analyze(text, variables, [current, truncated])

        expect(live).to be_a(Numeric)
        expect(scores).to eq('current' => live, 'truncated' => live)
      end

      it 'is never lower without truncation' do
        live, scores = analyze(text, variables, [fractional])

        expect(scores['fractional']).to be >= live
      end
    end

    it 'keeps the fractions today\'s rules drop under a resolver field', :aggregate_failures do
      live, scores = analyze('query { project(fullPath: "a/b") { mergeRequests(first: 5) { nodes { id } } } }', {},
        [current, fractional])

      expect(scores['current']).to eq(live)
      expect(scores['fractional']).to be > live
    end

    context 'when the schema leaves introspection fields out' do
      let(:text) { 'query { currentUser { id } }' }

      it 'leaves them out too', :aggregate_failures do
        counted, = analyze(text, {}, [current])
        allow(GitlabSchema).to receive(:max_complexity_count_introspection_fields).and_return(false)
        live, scores = analyze(text, {}, [current])

        expect(live).to be < counted
        expect(scores['current']).to eq(live)
      end
    end

    context 'when the schema uses its future cost calculation mode' do
      let(:text) { 'query { currentUser { username ... on User { username } } }' }
      let(:priced) do
        Gitlab::Graphql::Complexity::RuleSet.new(name: 'priced', version: 0,
          field_costs: { 'CurrentUser.username' => 5 })
      end

      it 'uses that mode too, pricing a field selected on an object and its interface at the dearer one',
        :aggregate_failures do
        _live, legacy = analyze(text, {}, [priced])
        allow(GitlabSchema).to receive(:complexity_cost_calculation_mode_for).and_return(:future)
        live, future = analyze(text, {}, [current, priced])

        expect(future['current']).to eq(live)
        expect(future['priced']).to be > legacy['priced']
      end
    end

    it 'scores several rule sets in one walk' do
      _live, scores = analyze('query { currentUser { id } }', {}, [current, fractional])

      expect(scores.keys).to eq(%w[current fractional])
    end
  end
end
