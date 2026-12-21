# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Namespaces::FeatureFlagActors, feature_category: :groups_and_projects do
  let_it_be(:root_group) { create(:group) }

  describe '#enabled?' do
    let(:feature_flag) { :enforce_locked_labels_on_merge }

    subject(:enabled) { described_class.new(group).enabled?(feature_flag, type: :ops) }

    context 'when the group is a root group' do
      let(:group) { root_group }

      it 'is true when the flag is enabled for the group' do
        stub_feature_flags(feature_flag => root_group)

        expect(enabled).to be(true)
      end

      it 'is false when the flag is disabled' do
        stub_feature_flags(feature_flag => false)

        expect(enabled).to be(false)
      end
    end

    context 'when the group is a subgroup' do
      let_it_be(:subgroup) { create(:group, parent: root_group) }
      let(:group) { subgroup }

      it 'is true when the flag is enabled only for the subgroup' do
        stub_feature_flags(feature_flag => subgroup)

        expect(enabled).to be(true)
      end

      it 'is true when the flag is enabled only for the root group' do
        stub_feature_flags(feature_flag => root_group)

        expect(enabled).to be(true)
      end

      it 'is false when the flag is disabled' do
        stub_feature_flags(feature_flag => false)

        expect(enabled).to be(false)
      end
    end

    it 'passes the type to Feature.enabled?', :aggregate_failures do
      expect(::Feature).to receive(:enabled?).with(:some_flag, root_group, type: :wip).and_return(false)

      expect(described_class.new(root_group).enabled?(:some_flag, type: :wip)).to be(false)
    end

    it 'defaults the type to development', :aggregate_failures do
      expect(::Feature).to receive(:enabled?).with(:some_flag, root_group, type: :development).and_return(true)

      expect(described_class.new(root_group).enabled?(:some_flag)).to be(true)
    end
  end
end
