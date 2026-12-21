# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::Graphql::Complexity::OperationScorer, feature_category: :api do
  include GraphqlQueryComplexityHelper

  let(:rule_sets) { [Gitlab::Graphql::Complexity::RuleSets::CURRENT, Gitlab::Graphql::Complexity::RuleSets::EXAMPLE] }
  let(:operation_name) { 'madeUpIssues' }
  let(:text) do
    <<~GRAPHQL
      query madeUpIssues($fullPath: ID!, $first: Int = 5, $search: String, $state: IssuableState = opened,
        $withCount: Boolean = false) {
        project(fullPath: $fullPath) {
          issues(first: $first, search: $search, state: $state) {
            nodes { id }
            count @include(if: $withCount)
          }
        }
      }
    GRAPHQL
  end

  subject(:result) { described_class.new(text, operation_name: operation_name, rule_sets: rule_sets).execute }

  describe '#execute' do
    it 'scores the operation with its defaults and placeholders, at its most expensive @include/@skip assignment' do
      variables = { 'fullPath' => '1', 'first' => 5, 'state' => 'opened' }
      expected = [true, false].map { |on| query_complexity_with_typename(text, variables.merge('withCount' => on)) }

      expect(result.scores['current']).to eq(expected.max)
    end

    it 'scores every rule set and the live analyzer', :aggregate_failures do
      expect(result.scores.keys).to eq(%w[current example])
      expect(result.live_score).to eq(result.scores['current'])
      expect(result.assignments).to eq(2)
    end

    it 'names the required variables that got a placeholder and where page sizes came from', :aggregate_failures do
      expect(result.placeholders).to eq(%w[fullPath])
      expect(result.page_size_variables).to eq('first' => 'default')
    end

    context 'when a page size is a required variable or an optional one without a default' do
      let(:operation_name) { 'madeUpPage' }
      let(:text) do
        <<~GRAPHQL
          query madeUpPage($fullPath: ID!, $pageSize: Int!, $last: Int) {
            project(fullPath: $fullPath) { issues(first: $pageSize, last: $last) { count } }
          }
        GRAPHQL
      end

      it 'says so', :aggregate_failures do
        expect(result.placeholders).to eq(%w[fullPath pageSize])
        expect(result.page_size_variables).to eq('pageSize' => 'placeholder', 'last' => 'unset')
      end
    end

    context 'when a null default leaves one field without a page size' do
      let(:operation_name) { 'madeUpUnbounded' }
      let(:text) do
        <<~GRAPHQL
          query madeUpUnbounded($first: Int = null, $pageSize: Int = 20) {
            project(fullPath: "a/b") { issues(first: $pageSize) { count } mergeRequests(first: $first) { count } }
          }
        GRAPHQL
      end

      it 'reports the variable as unset and the operation as having an unset page size', :aggregate_failures do
        expect(result.page_size_variables).to eq('first' => 'unset', 'pageSize' => 'default')
        expect(result.unset_page_size).to be(true)
      end
    end

    context 'when a default or a literal bounds each field with an unset page-size variable' do
      let(:operation_name) { 'madeUpBounded' }
      let(:text) do
        <<~GRAPHQL
          query madeUpBounded($first: Int = 20, $last: Int) {
            project(fullPath: "a/b") {
              issues(first: $first, last: $last) { count }
              mergeRequests(first: 5, last: $last) { count }
            }
          }
        GRAPHQL
      end

      it 'does not report an unset page size', :aggregate_failures do
        expect(result.page_size_variables).to eq('first' => 'default', 'last' => 'unset')
        expect(result.unset_page_size).to be(false)
      end
    end

    context 'with a list of enum values as a default' do
      let(:operation_name) { 'madeUpLabels' }
      let(:text) do
        <<~GRAPHQL
          query madeUpLabels($fullPath: ID!, $searchIn: [LabelSearchFieldList!]! = [TITLE, DESCRIPTION]) {
            project(fullPath: $fullPath) { labels(searchTerm: "a", searchIn: $searchIn) { count } }
          }
        GRAPHQL
      end

      it 'passes the default explicitly, which graphql-ruby accepts' do
        expect(result.scores['current']).to be > 0
      end
    end

    context 'with a fragment spread, a null default and an input object default' do
      let(:operation_name) { 'madeUpFiltered' }
      let(:text) do
        <<~GRAPHQL
          query madeUpFiltered($fullPath: ID!, $after: String = null,
            $not: NegatedIssueFilterInput = { authorUsername: ["someone"] }) {
            project(fullPath: $fullPath) { ...MadeUpIssueCount }
          }

          fragment MadeUpIssueCount on Project { issues(after: $after, not: $not) { count } }
        GRAPHQL
      end

      it 'passes the defaults as values' do
        variables = { 'fullPath' => '1', 'after' => nil, 'not' => { 'authorUsername' => ['someone'] } }

        expect(result.scores['current']).to eq(query_complexity_with_typename(text, variables))
      end
    end

    context 'with required list and enum variables' do
      let(:operation_name) { 'madeUpRequired' }
      let(:text) do
        <<~GRAPHQL
          query madeUpRequired($fullPath: ID!, $iids: [String!]!, $state: IssuableState!) {
            project(fullPath: $fullPath) { issues(iids: $iids, state: $state) { count } }
          }
        GRAPHQL
      end

      it 'gives each a placeholder the schema accepts', :aggregate_failures do
        expect(result.placeholders).to eq(%w[fullPath iids state])
        expect(result.scores['current']).to eq(result.live_score)
      end
    end

    context 'with a required input object variable' do
      let(:operation_name) { 'madeUpSetLabels' }
      let(:text) do
        <<~GRAPHQL
          mutation madeUpSetLabels($input: MergeRequestSetLabelsInput!) {
            mergeRequestSetLabels(input: $input) { errors }
          }
        GRAPHQL
      end

      it 'fills in its required fields with placeholders the schema accepts', :aggregate_failures do
        expect(result.placeholders).to eq(%w[input])
        expect(result.scores['current']).to eq(result.live_score)
      end
    end

    context 'when the operation is not in the document' do
      let(:operation_name) { 'somethingElse' }

      it 'raises' do
        expect { result }.to raise_error(described_class::Error, 'No operation named somethingElse')
      end
    end

    context 'when the operation does not validate' do
      let(:text) { 'query madeUpIssues { project(fullPath: "a/b") { noSuchField } }' }

      it 'raises' do
        expect { result }.to raise_error(described_class::Error, /noSuchField/)
      end
    end

    context 'when the analysis fails' do
      before do
        allow(GraphQL::Analysis).to receive(:analyze_query).and_return([GraphQL::AnalysisError.new('made-up timeout')])
      end

      it 'raises' do
        expect { result }.to raise_error(described_class::Error, 'Analysis failed: made-up timeout')
      end
    end
  end
end
