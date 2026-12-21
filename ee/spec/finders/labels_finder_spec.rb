# frozen_string_literal: true

require 'spec_helper'

RSpec.describe LabelsFinder, feature_category: :team_planning do
  describe '#execute' do
    let_it_be(:root_group) { create(:group, :public) }
    let_it_be(:private_subgroup) { create(:group, :private, parent: root_group) }
    let_it_be(:root_label) { create(:group_label, group: root_group) }
    let_it_be(:private_subgroup_label) { create(:group_label, group: private_subgroup) }

    let(:params) { { group_id: root_group.id, only_group_labels: true, include_descendant_groups: true } }

    subject(:execute) { described_class.new(user, params).execute }

    context 'when user has guest access to the root group' do
      let_it_be(:user) { create(:user, guest_of: root_group) }

      it 'includes labels from private descendant groups' do
        expect(execute).to contain_exactly(root_label, private_subgroup_label)
      end
    end

    context 'when user has minimal access to the root group' do
      let_it_be(:user) { create(:user) }

      before do
        stub_licensed_features(minimal_access_role: true)
        root_group.add_member(user, ::Gitlab::Access::MINIMAL_ACCESS)
      end

      it 'excludes labels from private descendant groups' do
        expect(execute).to contain_exactly(root_label)
      end

      context 'when including ancestor groups from a subgroup' do
        let_it_be(:public_subgroup) { create(:group, :public, parent: root_group) }
        let_it_be(:nested_private_subgroup) { create(:group, :private, parent: public_subgroup) }
        let_it_be(:public_subgroup_label) { create(:group_label, group: public_subgroup) }
        let_it_be(:nested_private_label) { create(:group_label, group: nested_private_subgroup) }

        let(:params) do
          { group_id: public_subgroup.id, only_group_labels: true, include_ancestor_groups: true,
            include_descendant_groups: true }
        end

        it 'excludes labels from private descendant groups' do
          expect(execute).to contain_exactly(root_label, public_subgroup_label)
        end
      end
    end
  end
end
