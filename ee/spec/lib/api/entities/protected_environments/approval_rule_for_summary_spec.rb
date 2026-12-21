# frozen_string_literal: true

require 'spec_helper'

RSpec.describe API::Entities::ProtectedEnvironments::ApprovalRuleForSummary, feature_category: :continuous_delivery do
  subject(:entity_json) { described_class.new(approval_rule).as_json }

  let(:approval_rule) { build(:protected_environment_approval_rule) }

  it 'exposes correct attributes' do
    expect(entity_json.keys).to contain_exactly(:id, :user_id, :group_id, :access_level, :access_level_description,
      :required_approvals, :deployment_approvals, :group_inheritance_type)
  end

  describe 'deployment_approvals' do
    let(:approval_rule) { create(:protected_environment_approval_rule) }

    before do
      # An approval from another deployment on the same rule.
      create(:deployment_approval, approval_rule: approval_rule)
    end

    it 'renders only the approvals attached for the summary' do
      summary_approval = create(:deployment_approval, approval_rule: approval_rule)
      approval_rule.approvals_for_summary = [summary_approval]

      expect(entity_json[:deployment_approvals].map { |approval| approval[:user][:id] })
        .to contain_exactly(summary_approval.user_id)
    end

    it 'renders no approvals when none are attached for the summary' do
      expect(entity_json[:deployment_approvals]).to be_empty
    end
  end

  describe 'group_id and access_level_description' do
    subject(:entity_json) { described_class.new(approval_rule, current_user: user).as_json }

    let(:user) { create(:user) }
    let(:group) { create(:group, :private) }
    let(:approval_rule) { build(:protected_environment_approval_rule, group: group) }

    it 'hides the group when the user cannot read it' do
      expect(entity_json).to include(group_id: nil, access_level_description: nil)
    end

    it 'shows the group when the user can read it' do
      group.add_guest(user)

      expect(entity_json).to include(group_id: group.id, access_level_description: group.name)
    end

    context 'when the rule is for a role' do
      let(:approval_rule) { build(:protected_environment_approval_rule, :maintainer_access) }

      it 'shows the role' do
        expect(entity_json).to include(group_id: nil, access_level_description: 'Maintainers')
      end
    end
  end
end
