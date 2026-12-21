# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Geo project repository registry links', feature_category: :geo_replication do
  include GraphqlHelpers
  include ::EE::GeoHelpers

  let_it_be(:current_user) { create(:user, :admin) }
  let_it_be(:secondary) { create(:geo_node) }
  let_it_be(:registry) { create(:geo_project_repository_registry) }

  let(:query) do
    <<~QUERY
      {
        geoNode {
          projectRepositoryRegistries(ids: ["#{registry.to_global_id}"]) {
            nodes {
              links {
                type
                path
              }
            }
          }
        }
      }
    QUERY
  end

  before do
    stub_current_geo_node(secondary)
    stub_current_node_name(secondary.name)
  end

  it 'returns the view, documentation and troubleshooting paths' do
    post_graphql(query, current_user: current_user)

    expect(graphql_data_at(:geo_node, :project_repository_registries, :nodes, :links)).to eq([
      { 'type' => 'VIEW_MODEL', 'path' => "/admin/projects/#{registry.project.full_path}" },
      { 'type' => 'MODEL_DOCS', 'path' => '/help/user/project/_index.md' },
      { 'type' => 'TROUBLESHOOTING', 'path' => '/help/administration/geo/replication/troubleshooting/common.md' }
    ])
  end
end
