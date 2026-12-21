# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Namespaces::Preloaders::SameRootAncestorPreloader, feature_category: :groups_and_projects do
  let_it_be_with_reload(:rootgroup) { create(:group) }
  let_it_be_with_reload(:subgroup) { create(:group, parent: rootgroup) }
  let_it_be_with_reload(:subgroup2) { create(:group, parent: subgroup) }

  describe '#execute' do
    it 'does nothing for single group' do
      expect(subgroup).not_to receive(:root_ancestor)

      described_class.new([subgroup]).execute
    end

    it 'sets the same root_ancestor for multiple groups', :aggregate_failures do
      described_class.new([rootgroup, subgroup, subgroup2]).execute

      control = ActiveRecord::QueryRecorder.new do
        expect(subgroup.root_ancestor).to be(rootgroup)
        expect(subgroup2.root_ancestor).to be(rootgroup)
      end

      expect(control.count).to eq(0)
    end
  end
end
