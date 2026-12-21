# frozen_string_literal: true

require 'spec_helper'

RSpec.describe GitlabSchema.types['GeoRegistryLinkType'], feature_category: :geo_replication do
  it { expect(described_class.graphql_name).to eq('GeoRegistryLinkType') }

  it 'exposes the correct link types' do
    expect(described_class.values.keys).to match_array(%w[VIEW_MODEL MODEL_DOCS TROUBLESHOOTING])
  end
end
