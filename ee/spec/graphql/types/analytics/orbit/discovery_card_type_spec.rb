# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Types::Analytics::Orbit::DiscoveryCardType, feature_category: :knowledge_graph do
  it { expect(described_class.graphql_name).to eq('OrbitDiscoveryCard') }
  it { expect(described_class).to have_graphql_fields(:show, :experiment_context) }
end
