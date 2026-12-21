# frozen_string_literal: true

require 'spec_helper'

RSpec.describe ProtectedRefAccess, feature_category: :source_code_management do
  describe '#humanize' do
    let_it_be(:project, freeze: false) { create(:project, :repository) }
    let_it_be(:protected_branch, freeze: false) do
      create(:protected_branch, project: project, default_access_level: false)
    end

    let_it_be(:owner) { create(:user, maintainer_of: project) }
    let_it_be(:project_member) { create(:user, developer_of: project) }
    let_it_be(:outsider) { create(:user) }

    subject(:description) { access_level.humanize(user) }

    context 'with a role access level' do
      let(:access_level) do
        build(:protected_branch_push_access_level, protected_branch: protected_branch,
          access_level: Gitlab::Access::MAINTAINER)
      end

      where(:user) { [nil, ref(:outsider), ref(:project_member)] }

      with_them do
        it { is_expected.to eq('Maintainers') }
      end
    end

    context 'with a deploy key access level' do
      let_it_be(:deploy_key) do
        create(:deploy_keys_project, :write_access, project: project, deploy_key: create(:deploy_key, user: owner))
          .deploy_key
      end

      let(:access_level) do
        build(:protected_branch_push_access_level, protected_branch: protected_branch, deploy_key: deploy_key)
      end

      context 'when the user can read the deploy key' do
        let(:user) { project_member }

        it { is_expected.to eq(deploy_key.title) }
      end

      context 'when the user cannot read the deploy key #security' do
        let(:user) { outsider }

        it { is_expected.to eq('Deploy key') }
      end

      context 'when the user is anonymous #security' do
        let(:user) { nil }

        it { is_expected.to eq('Deploy key') }
      end

      context 'when the deploy key no longer exists #security' do
        let(:user) { owner }
        let(:access_level) do
          build(:protected_branch_push_access_level, protected_branch: protected_branch,
            deploy_key: nil).tap { |level| level.deploy_key_id = non_existing_record_id }
        end

        it { is_expected.to eq('Deploy key') }
      end
    end
  end
end
