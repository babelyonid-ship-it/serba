# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Projects::Settings::BranchRulesHelper, feature_category: :source_code_management do
  include Devise::Test::ControllerHelpers

  let_it_be(:project) { build_stubbed(:project) }
  let_it_be(:user) { build_stubbed(:user) }

  describe '#branch_rules_data' do
    subject(:data) { helper.branch_rules_data(project) }

    before do
      allow(helper).to receive(:current_user).and_return(user)
    end

    it 'returns branch rules data' do
      expect(data).to include({
        project_path: project.full_path,
        protected_branches_path: project_settings_repository_path(project, anchor: 'js-protected-branches-settings'),
        branch_rules_path: project_settings_repository_path(project, anchor: 'branch-rules'),
        branches_path: project_branches_path(project),
        show_status_checks: 'false',
        show_approvers: 'false',
        show_code_owners: 'false',
        can_update_protected_branches: 'false',
        can_read_protected_branches: 'false'
      })
    end

    context 'when user can read protected branches' do
      before do
        stub_ability(user, project, read_protected_branch: true)
      end

      it { is_expected.to include(can_read_protected_branches: 'true') }
    end

    context 'when user can update protected branches' do
      before do
        stub_ability(user, project, update_protected_branch: true)
      end

      it { is_expected.to include(can_update_protected_branches: 'true') }
    end
  end
end
