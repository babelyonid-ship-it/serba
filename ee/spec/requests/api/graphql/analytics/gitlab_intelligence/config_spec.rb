# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Query.gitlabIntelligenceConfig', feature_category: :custom_dashboards_foundation do
  include GraphqlHelpers

  let_it_be(:current_user) { create(:user) }

  let(:query) { graphql_query_for(:gitlab_intelligence_config, {}, 'dataSourceClickhouse') }
  let(:config) { graphql_data_at(:gitlab_intelligence_config) }
  let(:clickhouse_enabled) { true }

  before do
    allow(::Gitlab::ClickHouse).to receive(:globally_enabled_for_analytics?).and_return(clickhouse_enabled)
  end

  it 'returns the configuration of the app', :aggregate_failures do
    post_graphql(query, current_user: current_user)

    expect(graphql_errors).to be_nil
    expect(config).to eq('dataSourceClickhouse' => true)
  end

  context 'when analytics do not read from ClickHouse' do
    let(:clickhouse_enabled) { false }

    it 'says so' do
      post_graphql(query, current_user: current_user)

      expect(config).to eq('dataSourceClickhouse' => false)
    end
  end

  it_behaves_like 'authorizing granular token permissions for GraphQL', :read_gitlab_intelligence do
    let(:user) { current_user }
    let(:boundary_object) { :instance }
    let(:request) { post_graphql(query, token: { personal_access_token: pat }) }
  end

  context 'when explore_gitlab_intelligence is disabled' do
    before do
      stub_feature_flags(explore_gitlab_intelligence: false)
    end

    it 'returns null', :aggregate_failures do
      post_graphql(query, current_user: current_user)

      expect(graphql_errors).to be_nil
      expect(config).to be_nil
    end
  end

  context 'when explore_gitlab_intelligence is enabled for another user' do
    before do
      stub_feature_flags(explore_gitlab_intelligence: create(:user))
    end

    it 'returns null' do
      post_graphql(query, current_user: current_user)

      expect(config).to be_nil
    end
  end

  context 'without a current user' do
    it 'returns null' do
      post_graphql(query)

      expect(config).to be_nil
    end
  end
end
