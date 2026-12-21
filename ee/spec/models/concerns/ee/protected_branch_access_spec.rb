# frozen_string_literal: true

require 'spec_helper'

RSpec.describe EE::ProtectedBranchAccess, feature_category: :source_code_management do
  describe '#humanize' do
    let_it_be(:group, freeze: false) { create(:group) }
    let_it_be(:project, freeze: false) { create(:project, :repository, group: group) }
    let_it_be(:protected_branch, freeze: false) do
      create(:protected_branch, project: project, default_access_level: false)
    end

    let_it_be(:member_role) { create(:member_role, namespace: group) }
    let_it_be(:outsider) { create(:user) }

    subject(:description) { access_level.humanize(user) }

    before do
      stub_licensed_features(custom_roles: true)
    end

    context 'with a member role access level' do
      let(:access_level) do
        build(:protected_branch_push_access_level, protected_branch: protected_branch, member_role: member_role)
      end

      where(:user) { [nil, ref(:outsider)] }

      with_them do
        it { is_expected.to eq(member_role.name) }
      end

      it 'does not require a user' do
        expect(access_level.humanize).to eq(member_role.name)
      end
    end

    context 'when the member role no longer exists' do
      let(:user) { outsider }
      let(:access_level) do
        build(:protected_branch_push_access_level, protected_branch: protected_branch)
          .tap { |level| level.member_role_id = non_existing_record_id }
      end

      it { is_expected.to eq('Custom Role') }
    end
  end
end
