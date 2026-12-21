# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Types::Ci::Catalog::BundledResources::VersionType, feature_category: :pipeline_composition do
  specify { expect(described_class.graphql_name).to eq('CiCatalogBundledResourceVersion') }

  it 'exposes the expected fields' do
    expect(described_class).to have_graphql_fields(:id, :name, :released_at, :components, :readme_html)
  end
end
