# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Query.ciCatalogBundledResources', feature_category: :pipeline_composition do
  include GraphqlHelpers

  let_it_be(:user) { create(:user) }
  let_it_be(:bundled_resource) do
    create(:ci_catalog_bundled_resource, name: 'SAST', full_path: 'components/sast', server_fqdn: 'gitlab.com')
  end

  let(:query) do
    graphql_query_for('ciCatalogBundledResources', {}, 'nodes { id name fullPath serverFqdn }')
  end

  subject(:nodes) { graphql_data.dig('ciCatalogBundledResources', 'nodes') }

  context 'when the ci_catalog_bundled_components flag is enabled' do
    before do
      post_graphql(query, current_user: user)
    end

    it 'returns the bundled resources on the cell' do
      expect(nodes).to be_present
      expect(nodes.first).to include('name' => 'SAST', 'fullPath' => 'components/sast')
    end
  end

  context 'with latestVersionName' do
    let(:query) do
      graphql_query_for('ciCatalogBundledResources', {}, 'nodes { id name latestVersionName }')
    end

    before_all do
      create(:ci_catalog_bundled_resource_version, bundled_resource: bundled_resource, semver: '1.0.0')
      create(:ci_catalog_bundled_resource_version, bundled_resource: bundled_resource, semver: '2.1.0')
    end

    it 'returns the highest semantic version' do
      post_graphql(query, current_user: user)

      expect(nodes.first).to include('latestVersionName' => '2.1.0')
    end

    it 'avoids N+1 queries when resolving versions for multiple resources' do
      post_graphql(query, current_user: user)

      control = ActiveRecord::QueryRecorder.new { post_graphql(query, current_user: user) }

      other_resource = create(:ci_catalog_bundled_resource, name: 'DAST', full_path: 'components/dast')
      create(:ci_catalog_bundled_resource_version, bundled_resource: other_resource, semver: '3.0.0')

      expect { post_graphql(query, current_user: user) }.not_to exceed_query_limit(control)
    end
  end

  context 'with versions and their components' do
    let(:query) do
      graphql_query_for('ciCatalogBundledResources', {}, <<~FIELDS)
        nodes {
          versions(first: 2) {
            nodes { name components { nodes { name includePath inputs { name } } } }
          }
        }
      FIELDS
    end

    def create_resource_with_components
      resource = create(:ci_catalog_bundled_resource)

      %w[1.0.0 2.0.0].each do |semver|
        version = create(:ci_catalog_bundled_resource_version, bundled_resource: resource, semver: semver)
        create(:ci_catalog_bundled_resource_component, version: version,
          spec: { 'inputs' => { 'stage' => { 'default' => 'test' } } })
      end
    end

    before_all do
      create_resource_with_components
    end

    it 'avoids N+1 queries when resolving versions and components for multiple resources' do
      post_graphql(query, current_user: user)

      control = ActiveRecord::QueryRecorder.new { post_graphql(query, current_user: user) }

      create_resource_with_components
      create_resource_with_components

      expect { post_graphql(query, current_user: user) }.not_to exceed_query_limit(control)
      expect(graphql_data_at(:ci_catalog_bundled_resources, :nodes, :versions, :nodes, :components, :nodes,
        :include_path).compact.size).to eq(6)
    end
  end

  context 'with the search argument' do
    let_it_be(:dast) do
      create(:ci_catalog_bundled_resource, name: 'DAST', description: 'Dynamic application security testing')
    end

    let(:query) do
      graphql_query_for('ciCatalogBundledResources', { search: search }, 'nodes { name }')
    end

    before do
      post_graphql(query, current_user: user)
    end

    context 'when the search term matches' do
      let(:search) { 'dynamic' }

      it 'returns only the matching bundled resources' do
        expect(nodes).to contain_exactly({ 'name' => 'DAST' })
      end
    end

    context 'when the search term does not match' do
      let(:search) { 'fuzzing' }

      it 'returns no bundled resources' do
        expect(nodes).to be_empty
      end
    end

    context 'when the search term is shorter than the minimum length' do
      let(:search) { 'da' }

      it 'returns no bundled resources' do
        expect(nodes).to be_empty
      end
    end
  end

  describe 'sorting and pagination' do
    let_it_be(:alpha) do
      create(:ci_catalog_bundled_resource, name: 'Alpha', latest_released_at: '2026-01-01T00:00:00Z')
    end

    let_it_be(:beta_1) do
      create(:ci_catalog_bundled_resource, name: 'Beta', latest_released_at: '2026-02-01T00:00:00Z')
    end

    let_it_be(:beta_2) do
      create(:ci_catalog_bundled_resource, name: 'Beta', latest_released_at: '2026-02-01T00:00:00Z')
    end

    let_it_be(:gamma) { create(:ci_catalog_bundled_resource, name: 'Gamma', latest_released_at: nil) }

    let(:current_user) { user }
    let(:data_path) { [:ci_catalog_bundled_resources] }

    def pagination_query(params)
      graphql_query_for(:ci_catalog_bundled_resources, params, "#{page_info} nodes { id }")
    end

    context 'without a sort argument' do
      it_behaves_like 'sorted paginated query' do
        include_context 'no sort argument'

        let(:first_param) { 2 }
        let(:all_records) { [bundled_resource, alpha, beta_1, beta_2, gamma].map { |r| r.to_global_id.to_s } }
      end
    end

    context 'when sorting by name ascending' do
      it_behaves_like 'sorted paginated query' do
        let(:sort_param) { :NAME_ASC }
        let(:first_param) { 2 }
        let(:all_records) { [alpha, beta_1, beta_2, gamma, bundled_resource].map { |r| r.to_global_id.to_s } }
      end
    end

    context 'when sorting by name descending' do
      it_behaves_like 'sorted paginated query' do
        let(:sort_param) { :NAME_DESC }
        let(:first_param) { 3 }
        let(:all_records) { [bundled_resource, gamma, beta_2, beta_1, alpha].map { |r| r.to_global_id.to_s } }
      end
    end

    context 'when sorting by latest release date ascending' do
      it_behaves_like 'sorted paginated query' do
        let(:sort_param) { :LATEST_RELEASED_AT_ASC }
        let(:first_param) { 4 }
        let(:all_records) { [alpha, beta_1, beta_2, bundled_resource, gamma].map { |r| r.to_global_id.to_s } }
      end
    end

    context 'when sorting by latest release date descending' do
      it_behaves_like 'sorted paginated query' do
        let(:sort_param) { :LATEST_RELEASED_AT_DESC }
        let(:first_param) { 4 }
        let(:all_records) { [beta_2, beta_1, alpha, gamma, bundled_resource].map { |r| r.to_global_id.to_s } }
      end
    end
  end

  context 'when the ci_catalog_bundled_components flag is disabled' do
    before do
      stub_feature_flags(ci_catalog_bundled_components: false)
      post_graphql(query, current_user: user)
    end

    it 'returns no bundled resources' do
      expect(nodes).to be_empty
    end

    context 'with the search and sort arguments' do
      let(:query) do
        graphql_query_for('ciCatalogBundledResources', { search: 'sast', sort: :NAME_ASC }, 'nodes { id }')
      end

      it 'returns no bundled resources' do
        expect(nodes).to be_empty
      end
    end
  end

  it_behaves_like 'authorizing granular token permissions for GraphQL', :read_catalog_bundled_resource do
    let(:boundary_object) { :instance }
    let(:request) { post_graphql(query, token: { personal_access_token: pat }) }
  end
end
