# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Types::Analytics::Orbit::DiscoveryCardPageEnum, feature_category: :knowledge_graph do
  it { expect(described_class.graphql_name).to eq('OrbitDiscoveryCardPage') }

  it 'has a value for each page the card is built for' do
    expect(described_class.values.transform_values(&:value)).to eq(
      ::Analytics::Orbit::DiscoveryCard::PAGES.index_by { |page| page.to_s.upcase }
    )
  end
end
