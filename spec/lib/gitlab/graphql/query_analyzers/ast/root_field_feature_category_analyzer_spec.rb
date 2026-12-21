# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::Graphql::QueryAnalyzers::AST::RootFieldFeatureCategoryAnalyzer, feature_category: :api do
  let(:schema) do
    project_type = Class.new(Types::BaseObject) do
      graphql_name 'FeatureCategoryTestProject'

      field :name, GraphQL::Types::String, null: true
      field :issue_count, GraphQL::Types::Int, null: true, feature_category: :team_planning
    end

    resolver = Class.new(Resolvers::BaseResolver) do
      feature_category :user_profile

      type GraphQL::Types::String, null: true
    end

    query_type = Class.new(Types::BaseObject) do
      graphql_name 'Query'

      field :project, project_type, null: true, feature_category: :groups_and_projects
      field :other_project, project_type, null: true, feature_category: :groups_and_projects
      field :username, resolver: resolver
      field :untagged, GraphQL::Types::String, null: true
    end

    Class.new(GraphQL::Schema) { query(query_type) }
  end

  subject(:result) do
    query = GraphQL::Query.new(schema, query_string)

    GraphQL::Analysis::AST.analyze_query(query, [described_class], multiplex_analyzers: []).first
  end

  context 'when root fields declare categories' do
    let(:query_string) { '{ a: project { name } b: otherProject { name } username untagged }' }

    it 'returns the distinct categories, sorted and comma-separated' do
      expect(result).to eq('groups_and_projects,user_profile')
    end
  end

  context 'when the same root field is selected twice with aliases' do
    let(:query_string) { '{ a: project { name } b: project { name } }' }

    it 'returns the category once' do
      expect(result).to eq('groups_and_projects')
    end
  end

  context 'when only a nested field declares a category' do
    let(:query_string) { '{ untagged project { issueCount } }' }

    it 'ignores the nested field' do
      expect(result).to eq('groups_and_projects')
    end
  end

  context 'when no root field declares a category' do
    let(:query_string) { '{ untagged __typename }' }

    it { is_expected.to be_nil }
  end

  context 'when root fields are selected through fragments' do
    let(:query_string) do
      <<~GRAPHQL
        query { ...RootFields ... on Query { username } }
        fragment RootFields on Query { project { name } }
      GRAPHQL
    end

    it 'includes their categories' do
      expect(result).to eq('groups_and_projects,user_profile')
    end
  end

  context 'when a root field is skipped by a directive' do
    let(:query_string) { '{ project { name } username @skip(if: true) }' }

    it 'ignores the skipped field' do
      expect(result).to eq('groups_and_projects')
    end
  end
end
