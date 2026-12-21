# frozen_string_literal: true

require 'fast_spec_helper'

RSpec.describe Gitlab::Graphql::Complexity::RuleSets, feature_category: :api do
  describe '.all' do
    it 'starts with today\'s rules, and every rule set has a unique name and a version', :aggregate_failures do
      expect(described_class.all.first).to be(described_class::CURRENT)
      expect(described_class.all.map(&:name)).to eq(described_class.all.map(&:name).uniq)
      expect(described_class.all.map(&:version)).to all(be_a(Integer))
    end
  end

  describe 'SHADOW' do
    it 'is a candidate the offline evaluator can score, not today\'s rules or the example', :aggregate_failures do
      expect(described_class.all).to include(described_class::SHADOW)
      expect(described_class::SHADOW).not_to be(described_class::CURRENT)
      expect(described_class::SHADOW).not_to be(described_class::EXAMPLE)
    end
  end

  describe '.find' do
    it 'finds a rule set by name' do
      expect(described_class.find('example')).to be(described_class::EXAMPLE)
    end

    it 'names the known rule sets when the name is unknown' do
      expect { described_class.find('nope') }
        .to raise_error(described_class::UnknownRuleSetError, /'nope'. Known: current, fractional, example/)
    end
  end
end
