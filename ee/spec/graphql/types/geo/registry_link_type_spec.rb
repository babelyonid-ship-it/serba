# frozen_string_literal: true

require 'spec_helper'

RSpec.describe GitlabSchema.types['GeoRegistryLink'], feature_category: :geo_replication do
  it 'has the expected fields' do
    expect(described_class).to have_graphql_fields(:type, :text, :path).only
  end

  it 'has non-null string fields' do
    expect(described_class.fields.values_at('text', 'path'))
      .to all(have_attributes(type: GraphQL::Types::String.to_non_null_type))
  end

  it 'has a non-null type enum field' do
    expect(described_class.fields['type'].type).to eq(Types::Geo::RegistryLinkTypeEnum.to_non_null_type)
  end
end
