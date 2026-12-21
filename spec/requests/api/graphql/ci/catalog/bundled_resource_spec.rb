# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Query.ciCatalogBundledResource', feature_category: :pipeline_composition do
  include GraphqlHelpers

  let_it_be(:user) { create(:user) }
  let_it_be(:bundled_resource) do
    create(:ci_catalog_bundled_resource, name: 'SAST', full_path: 'components/sast', server_fqdn: 'gitlab.com')
  end

  let_it_be(:v1_0_0) do
    create(:ci_catalog_bundled_resource_version, bundled_resource: bundled_resource, semver: '1.0.0',
      released_at: 3.days.ago)
  end

  let_it_be(:v1_1_0) do
    create(:ci_catalog_bundled_resource_version, bundled_resource: bundled_resource, semver: 'v1.1.0',
      released_at: 2.days.ago)
  end

  let_it_be(:v2_0_0) do
    create(:ci_catalog_bundled_resource_version, bundled_resource: bundled_resource, semver: '2.0.0',
      released_at: 1.day.ago)
  end

  let(:arguments) { { server_fqdn: 'gitlab.com', full_path: 'components/sast' } }
  let(:fields) { 'id name fullPath serverFqdn' }
  let(:query) { graphql_query_for('ciCatalogBundledResource', arguments, fields) }

  subject(:resource_data) { graphql_data['ciCatalogBundledResource'] }

  it 'returns the bundled resource with the natural key' do
    post_graphql(query, current_user: user)

    expect(resource_data).to include('name' => 'SAST', 'fullPath' => 'components/sast', 'serverFqdn' => 'gitlab.com')
  end

  context 'when the natural key differs in case' do
    let(:arguments) { { server_fqdn: 'GitLab.com', full_path: 'Components/SAST' } }

    it 'returns the bundled resource' do
      post_graphql(query, current_user: user)

      expect(resource_data).to include('fullPath' => 'components/sast')
    end
  end

  context 'when no bundled resource has the natural key' do
    let(:arguments) { { server_fqdn: 'gitlab.com', full_path: 'components/missing' } }

    it 'returns null' do
      post_graphql(query, current_user: user)

      expect(graphql_errors).to be_nil
      expect(resource_data).to be_nil
    end
  end

  context 'when the ci_catalog_bundled_components flag is disabled' do
    before do
      stub_feature_flags(ci_catalog_bundled_components: false)
    end

    it 'returns null' do
      post_graphql(query, current_user: user)

      expect(graphql_errors).to be_nil
      expect(resource_data).to be_nil
    end
  end

  describe 'versions' do
    let(:version_arguments) { {} }
    let(:fields) do
      query_graphql_field(:versions, version_arguments, 'count nodes { id name releasedAt } pageInfo { endCursor }')
    end

    let(:version_names) { resource_data.dig('versions', 'nodes').pluck('name') }

    it 'returns the versions, newest semantic version first' do
      post_graphql(query, current_user: user)

      expect(version_names).to eq(%w[2.0.0 v1.1.0 1.0.0])
      expect(resource_data.dig('versions', 'nodes').first).to include(
        'id' => v2_0_0.to_global_id.to_s,
        'releasedAt' => v2_0_0.released_at.iso8601
      )
      expect(resource_data.dig('versions', 'count')).to eq(3)
    end

    context 'with a name' do
      let(:version_arguments) { { name: '1.1.0' } }

      it 'returns the version with that name' do
        post_graphql(query, current_user: user)

        expect(version_names).to eq(%w[v1.1.0])
      end
    end

    context 'with a search term' do
      let(:version_arguments) { { search: '1.' } }

      it 'returns the matching versions, newest first' do
        post_graphql(query, current_user: user)

        expect(version_names).to eq(%w[v1.1.0 1.0.0])
      end
    end

    describe 'pagination' do
      let(:fields) do
        query_graphql_field(:versions, version_arguments, 'nodes { name } pageInfo { endCursor hasNextPage }')
      end

      let(:version_arguments) { { first: 2 } }

      it 'returns the next page from the end cursor of the first page' do
        post_graphql(query, current_user: user)

        expect(version_names).to eq(%w[2.0.0 v1.1.0])
        expect(resource_data.dig('versions', 'pageInfo', 'hasNextPage')).to be(true)

        end_cursor = resource_data.dig('versions', 'pageInfo', 'endCursor')
        next_query = graphql_query_for('ciCatalogBundledResource', arguments,
          query_graphql_field(:versions, { first: 2, after: end_cursor }, 'nodes { name } pageInfo { hasNextPage }'))

        post_graphql(next_query, current_user: user)

        expect(graphql_data_at(:ci_catalog_bundled_resource, :versions, :nodes, :name)).to eq(%w[1.0.0])
        expect(graphql_data_at(:ci_catalog_bundled_resource, :versions, :page_info, :has_next_page)).to be(false)
      end

      it 'loads only the requested page' do
        recorder = ActiveRecord::QueryRecorder.new { post_graphql(query, current_user: user) }

        version_queries = recorder.log.grep(/FROM "catalog_bundled_resource_versions"/)

        expect(version_queries).to be_present
        expect(version_queries).to all(include('LIMIT 3'))
      end
    end
  end

  describe 'components' do
    let(:fields) do
      query_graphql_field(:versions, { first: 1 },
        'nodes { name components { nodes { id name includePath inputs { name required default } } } }')
    end

    let_it_be(:component) do
      create(:ci_catalog_bundled_resource_component, version: v2_0_0, name: 'sast',
        spec: { 'inputs' => { 'stage' => { 'default' => 'test' }, 'job_name' => {} },
                'inputs_order' => %w[job_name stage] })
    end

    it 'returns the components of the version with their include path and inputs' do
      post_graphql(query, current_user: user)

      expect(resource_data.dig('versions', 'nodes', 0, 'components', 'nodes')).to contain_exactly(
        {
          'id' => component.to_global_id.to_s,
          'name' => 'sast',
          'includePath' => 'gitlab.com/components/sast/sast@2.0.0',
          'inputs' => [
            { 'name' => 'job_name', 'required' => true, 'default' => nil },
            { 'name' => 'stage', 'required' => false, 'default' => 'test' }
          ]
        }
      )
    end

    it_behaves_like 'authorizing granular token permissions for GraphQL with a skipped child type',
      :read_catalog_bundled_resource do
      let(:boundary_object) { :instance }
      let(:request) { post_graphql(query, token: { personal_access_token: pat }) }
      let(:fields) { query_graphql_field(:versions, { first: 1 }, 'nodes { components { nodes { includePath } } }') }
      let(:skipped_data_path) { %i[ciCatalogBundledResource versions nodes components nodes includePath] }
    end
  end

  describe 'readmeHtml' do
    let(:version_arguments) { { name: 'v1.1.0' } }
    let(:fields) { query_graphql_field(:versions, version_arguments, 'nodes { readmeHtml }') }
    let(:readme_html) { Nokogiri::HTML.fragment(resource_data.dig('versions', 'nodes', 0, 'readmeHtml')) }

    before_all do
      Ci::Catalog::BundledResources::Version.find(v1_1_0.id)
        .update!(readme: '[Usage](docs/usage.md) ![Logo](images/logo.png)')
    end

    it 'renders the readme with relative links pointing to the source project', :aggregate_failures do
      post_graphql(query, current_user: user)

      expect(graphql_errors).to be_nil
      expect(readme_html.at_css('a[data-canonical-src="docs/usage.md"]')['href'])
        .to eq('https://gitlab.com/components/sast/-/blob/v1.1.0/docs/usage.md')
      expect(readme_html.at_css('img')['data-src'])
        .to eq('https://gitlab.com/components/sast/-/raw/v1.1.0/images/logo.png')
    end

    context 'when requested on more than one version' do
      let(:version_arguments) { { first: 2 } }

      it 'limits the request to one version at a time' do
        post_graphql(query, current_user: user)

        expect_graphql_errors_to_include(
          /"readmeHtml" field can be requested only for 1 CiCatalogBundledResourceVersion\(s\) at a time./
        )
      end
    end
  end

  it_behaves_like 'authorizing granular token permissions for GraphQL', :read_catalog_bundled_resource do
    let(:boundary_object) { :instance }
    let(:request) { post_graphql(query, token: { personal_access_token: pat }) }
  end
end
