# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::Graphql::Complexity::ShadowScore, feature_category: :api do
  let(:rule_set) do
    # 0.11 + (0.33 + 0.56) is 1.0000000000000002 in floating point
    Gitlab::Graphql::Complexity::RuleSet.new(
      name: 'candidate',
      version: 3,
      field_costs: { 'Query.currentUser' => 0.11, 'CurrentUser.id' => 0.33, 'CurrentUser.username' => 0.56 }
    )
  end

  let(:text) { 'query { currentUser { id username } }' }
  let(:max_complexity) { nil }
  let(:query) { GraphQL::Query.new(GitlabSchema, text, max_complexity: max_complexity) }

  subject(:log_fields) { described_class.new(rule_set).log_fields(query) }

  it 'logs the score, rounded once, the rule set and its version, and how long it took', :aggregate_failures do
    expect(log_fields).to match(
      Labkit::Fields::GRAPHQL_COMPLEXITY_SHADOW => 1.0,
      Labkit::Fields::GRAPHQL_COMPLEXITY_SHADOW_VERSION => 'candidate.v3',
      Labkit::Fields::GRAPHQL_COMPLEXITY_SHADOW_DURATION_S => a_kind_of(Float)
    )
    expect(log_fields[Labkit::Fields::GRAPHQL_COMPLEXITY_SHADOW]).to be_a(Float)
  end

  it 'logs how long the walk took' do
    clock = 10.0
    allow(Gitlab::Metrics::System).to receive(:monotonic_time) { clock }
    allow(GraphQL::Analysis).to receive(:analyze_query).and_wrap_original do |original, *args, **kwargs|
      clock += 2.5
      original.call(*args, **kwargs)
    end

    expect(log_fields[Labkit::Fields::GRAPHQL_COMPLEXITY_SHADOW_DURATION_S]).to eq(2.5)
  end

  context 'when every field is skipped' do
    let(:text) { 'query { currentUser @skip(if: true) { id } }' }

    it 'logs the score as a Float, though the calculator gives an Integer' do
      expect(log_fields[Labkit::Fields::GRAPHQL_COMPLEXITY_SHADOW]).to eq(0.0).and be_a(Float)
    end
  end

  it 'logs the shadow rule set by default' do
    fields = described_class.new.log_fields(query)

    expect(fields[Labkit::Fields::GRAPHQL_COMPLEXITY_SHADOW_VERSION]).to eq('fractional.v1')
  end

  context 'with a resolver field' do
    let(:text) { 'query { project(fullPath: "a/b") { mergeRequests(first: 5) { nodes { id title } } } }' }
    let(:rule_set) { Gitlab::Graphql::Complexity::RuleSets::FRACTIONAL }

    it 'logs the score the calculator gives, with its fractions' do
      score = GraphQL::Analysis.analyze_query(query, [Gitlab::Graphql::Complexity::Calculator.analyzer([rule_set])])
        .first.fetch('fractional')

      expect(log_fields[Labkit::Fields::GRAPHQL_COMPLEXITY_SHADOW]).to eq(score.round(described_class::PRECISION))
    end
  end

  describe 'whether the query would exceed its limit' do
    where(:case_name, :max_complexity, :exceeds) do
      [
        ['over the limit', 0, true],
        ['at the limit only before rounding', 1, false],
        ['under the limit', 2, false]
      ]
    end

    with_them do
      it 'compares the rounded score with the query\'s limit, strictly, like today\'s limit' do
        expect(log_fields[Labkit::Fields::GRAPHQL_COMPLEXITY_SHADOW_EXCEEDS_LIMIT]).to be(exceeds)
      end
    end

    context 'when a field has a negative cost' do
      let(:rule_set) do
        Gitlab::Graphql::Complexity::RuleSet.new(
          name: 'candidate',
          version: 3,
          field_costs: { 'Query.currentUser' => 3, 'CurrentUser.id' => 0, 'Query.echo' => -10 }
        )
      end

      let(:text) { 'query { currentUser { id } echo(text: "a") }' }
      let(:max_complexity) { 2 }

      # The schema's legacy mode adds the negative cost to its sibling. The limit uses future
      # mode, which counts it as 0.
      it 'compares the score the limit would check, not the logged one', :aggregate_failures do
        expect(log_fields[Labkit::Fields::GRAPHQL_COMPLEXITY_SHADOW]).to eq(0.0)
        expect(log_fields[Labkit::Fields::GRAPHQL_COMPLEXITY_SHADOW_EXCEEDS_LIMIT]).to be(true)
      end
    end

    context 'when the query has no limit' do
      let(:max_complexity) { nil }

      it 'leaves the flag out' do
        expect(log_fields).not_to have_key(Labkit::Fields::GRAPHQL_COMPLEXITY_SHADOW_EXCEEDS_LIMIT)
      end
    end
  end

  context 'when the walk stops without a score' do
    where(:case_name, :analysis_result) do
      [
        ['a timeout', [GraphQL::Analysis::TimeoutError.new]],
        ['an authorization error', []]
      ]
    end

    with_them do
      let(:max_complexity) { 1 }

      before do
        allow(GraphQL::Analysis).to receive(:analyze_query).and_return(analysis_result)
      end

      it 'logs only the version and the duration' do
        expect(log_fields).to match(
          Labkit::Fields::GRAPHQL_COMPLEXITY_SHADOW_VERSION => 'candidate.v3',
          Labkit::Fields::GRAPHQL_COMPLEXITY_SHADOW_DURATION_S => a_kind_of(Float)
        )
      end
    end
  end
end
