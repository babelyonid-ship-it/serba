# frozen_string_literal: true

require 'spec_helper'

RSpec.describe GitlabSchema.types['CiCatalogBundledResourceSort'], feature_category: :pipeline_composition do
  it { expect(described_class.graphql_name).to eq('CiCatalogBundledResourceSort') }

  it 'exposes the bundled catalog resource sort orders' do
    expect(described_class.values.keys).to match_array(%w[NAME_ASC NAME_DESC LATEST_RELEASED_AT_ASC
      LATEST_RELEASED_AT_DESC])
  end
end
