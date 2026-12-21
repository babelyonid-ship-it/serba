# frozen_string_literal: true

require 'spec_helper'

RSpec.describe EE::ProtectedRefAccess, feature_category: :source_code_management do
  describe '#humanize' do
    let_it_be(:project, freeze: false) { create(:project, :repository) }
    let_it_be(:protected_branch, freeze: false) do
      create(:protected_branch, project: project, default_access_level: false)
    end

    let_it_be(:private_group) { create(:group, :private) }
    let_it_be(:public_group) { create(:group, :public) }
    let_it_be(:group_member) { create(:user, guest_of: private_group) }
    let_it_be(:outsider) { create(:user) }

    subject(:description) { access_level.humanize(user) }

    before do
      stub_licensed_features(protected_refs_for_users: true)
    end

    context 'with a group access level' do
      let(:group) { private_group }
      let(:access_level) do
        build(:protected_branch_push_access_level, protected_branch: protected_branch, group: group)
      end

      context 'when the user can read the group' do
        let(:user) { group_member }

        it { is_expected.to eq(group.name) }
      end

      context 'when the user is not a member of the private group #security' do
        let(:user) { outsider }

        it { is_expected.to eq('Group') }
      end

      context 'when the user is anonymous #security' do
        let(:user) { nil }

        it { is_expected.to eq('Group') }
      end

      context 'when the group is public' do
        let(:group) { public_group }
        let(:user) { nil }

        it { is_expected.to eq(group.name) }
      end

      context 'when the group no longer exists #security' do
        let(:user) { outsider }
        let(:access_level) do
          build(:protected_branch_push_access_level, protected_branch: protected_branch)
            .tap { |level| level.group_id = non_existing_record_id }
        end

        it { is_expected.to eq('Group') }
      end
    end

    context 'with a role access level' do
      let(:user) { nil }
      let(:access_level) do
        build(:protected_branch_push_access_level, protected_branch: protected_branch,
          access_level: Gitlab::Access::DEVELOPER)
      end

      it { is_expected.to eq('Developers + Maintainers') }
    end
  end
end
