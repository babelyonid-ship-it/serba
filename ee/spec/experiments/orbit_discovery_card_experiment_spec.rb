# frozen_string_literal: true

require 'spec_helper'

RSpec.describe OrbitDiscoveryCardExperiment, :experiment, feature_category: :knowledge_graph do
  let_it_be(:group) { build_stubbed(:group) }

  subject(:card) { experiment(:orbit_discovery_card, namespace: group) }

  it 'declares the top-level group as its context key' do
    expect(described_class.context_keys).to eq(%i[namespace])
  end

  it 'is rolled out by top-level group' do
    expect(card.flipper_id).to eq(group.flipper_id)
  end

  context 'with the candidate experience' do
    before do
      stub_experiments(orbit_discovery_card: :candidate)
    end

    it 'shows the card' do
      expect(card.run).to be(true)
    end
  end

  context 'with the control experience' do
    before do
      stub_experiments(orbit_discovery_card: :control)
    end

    it 'does not show the card' do
      expect(card.run).to be(false)
    end
  end
end
