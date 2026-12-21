# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Types::Ai::Catalog::ItemConsumerSoftwareFactoryType, feature_category: :dap_triggers do
  specify { expect(described_class.graphql_name).to eq('AiCatalogItemConsumerSoftwareFactory') }

  it 'has the expected fields' do
    expect(described_class).to have_graphql_fields(
      :newer_version_available, :definition_update_available, :must_update, :last_triggers_build
    )
  end

  specify { expect(described_class).to require_graphql_authorizations(:read_ai_catalog_software_factory) }

  it 'requires the Software Factory read permission on the project for granular tokens', :aggregate_failures do
    directives = described_class.directives.select { |d| d.is_a?(::Directives::Authz::GranularScope) }

    expect(directives.size).to eq(1)
    expect(directives.first.arguments.to_h).to include(
      permissions: %w[read_ai_catalog_software_factory], boundary: 'project', boundary_type: 'project'
    )
  end
end
