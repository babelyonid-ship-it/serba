# frozen_string_literal: true

require 'spec_helper'

RSpec.describe ComplianceManagement::ComplianceRequirements::Fields::AgentBranchRestrictionsEnforced,
  feature_category: :compliance_management do
  let_it_be(:group) { create(:group) }
  let_it_be_with_reload(:project) { create(:project, :small_repo, namespace: group) }
  let_it_be(:agent) { create(:user, :ai_service_account) }
  let_it_be(:human_maintainer) { create(:user, maintainer_of: project) }

  let(:default_branch) { project.default_branch }

  subject(:result) { described_class.new(project).value }

  before_all do
    project.add_developer(agent)
  end

  before do
    stub_licensed_features(protected_refs_for_users: true)
    allow(::Ai::DuoWorkflow).to receive(:duo_agent_platform_available?).with(group).and_return(true)
  end

  # @note Without access levels, the branch allows "No one" to push.
  def protect_branch(name, access_levels: nil, on_group: false)
    traits = access_levels ? [] : [:no_one_can_push]
    owner = on_group ? { project: nil, group: project.group } : { project: project }

    build(:protected_branch, *traits, :maintainers_can_merge,
      **owner, name: name, default_push_level: false).tap do |branch|
      access_levels&.call(branch)
      branch.save!
    end
  end

  def protect_default_branch(access_levels: nil)
    protect_branch(default_branch, access_levels: access_levels)
  end

  def protect_duo_namespace(access_levels: nil)
    protect_branch('duo/*', access_levels: access_levels)
  end

  def developers_can_push
    ->(branch) { branch.push_access_levels.new(access_level: Gitlab::Access::DEVELOPER) }
  end

  # @note Pins what Git allows next to the control's verdict for the rule shapes tested here. New shapes,
  #   such as ancestor groups in https://gitlab.com/gitlab-org/gitlab/-/issues/427486, need new examples.
  def expect_control_to_match_git(push_allowed:, account: agent)
    access_level = project.protected_branches.find_by!(name: default_branch).push_access_levels.sole

    aggregate_failures do
      expect(access_level.check_access(account, project)).to be(push_allowed)
      expect(result).to be(!push_allowed)
    end
  end

  context 'when the project has no group' do
    let_it_be(:user) { create(:user, :with_namespace) }
    let_it_be(:user_project) { create(:project, namespace: user.namespace) }

    it 'returns not applicable' do
      expect(described_class.new(user_project).value)
        .to be :not_applicable
    end
  end

  context 'when the Agent Platform is disabled for the group' do
    before do
      allow(::Ai::DuoWorkflow).to receive(:duo_agent_platform_available?).with(group).and_return(false)
    end

    it 'returns not applicable' do
      expect(result).to be :not_applicable
    end

    it 'returns not applicable even when the branch restrictions are compliant' do
      protect_default_branch
      protect_duo_namespace(access_levels: developers_can_push)

      expect(result).to be :not_applicable
    end
  end

  context 'when the project has no agent accounts' do
    let_it_be(:project_without_agents) { create(:project, namespace: group) }

    it 'returns not applicable' do
      expect(described_class.new(project_without_agents).value)
        .to be :not_applicable
    end

    it 'ignores service accounts without composite identity that no flow trigger uses' do
      project_without_agents.add_developer(create(:service_account))

      expect(described_class.new(project_without_agents).value)
        .to be :not_applicable
    end
  end

  context 'when the only agent is the account of a flow trigger' do
    let_it_be_with_reload(:project) { create(:project, :small_repo, namespace: group) }
    let_it_be(:trigger_account) { create(:service_account) }
    let_it_be(:non_agent_service_account) { create(:service_account) }

    before_all do
      project.add_maintainer(non_agent_service_account)
    end

    before do
      protect_default_branch(access_levels: ->(branch) {
        branch.push_access_levels.new(access_level: Gitlab::Access::MAINTAINER)
      })
      protect_duo_namespace(access_levels: developers_can_push)
    end

    context 'when the trigger is autonomous' do
      let_it_be(:autonomous_account) { create(:service_account, composite_identity_enforced: false) }

      before do
        stub_application_setting(instance_level_ai_beta_features_enabled: true)
        project.project_setting.update!(duo_scheduled_triggers_enabled: true)
        create(:ai_flow_trigger, :autonomous, project: project, autonomous_service_account: autonomous_account)
      end

      it 'returns false when the account can push to the default branch' do
        project.add_maintainer(autonomous_account)

        expect(result).to be false
      end

      it 'returns true when branch rules keep the account out' do
        project.add_developer(autonomous_account)

        expect(result).to be true
      end

      it 'returns not applicable when the account is not authorized on the project' do
        expect(result).to be :not_applicable
      end
    end

    context 'when the trigger runs from a config file as a service account' do
      before_all do
        project.add_maintainer(trigger_account)
      end

      it 'returns false when the account can push to the default branch' do
        create(:ai_flow_trigger, project: project, user: trigger_account)

        expect(result).to be false
      end

      it 'returns not applicable when the trigger is inactive' do
        create(:ai_flow_trigger, :inactive, project: project, user: trigger_account)

        expect(result).to be :not_applicable
      end

      it 'ignores a trigger on another project that runs as an account authorized here' do
        create(:ai_flow_trigger, project: create(:project, namespace: group), user: trigger_account)

        expect(result).to be :not_applicable
      end

      it 'ignores a blocked trigger account' do
        create(:ai_flow_trigger, project: project, user: trigger_account)
        User.find(trigger_account.id).block!

        expect(result).to be :not_applicable
      end
    end
  end

  context 'when the default branch is not protected' do
    it 'returns false' do
      expect(result).to be false
    end
  end

  context 'when the repository is empty' do
    let_it_be_with_reload(:project) { create(:project, :empty_repo, namespace: group) }

    before_all do
      project.add_developer(agent)
    end

    def set_group_default_branch_protection(protection)
      project.namespace.namespace_settings.update!(default_branch_protection_defaults: protection)
    end

    before do
      set_group_default_branch_protection(Gitlab::Access::BranchProtection.protected_fully)
      protect_duo_namespace(access_levels: developers_can_push)
    end

    it 'returns true when the group default protection keeps developers from the initial push' do
      expect(result).to be true
    end

    it 'returns false when the group default protection lets developers make the initial push' do
      set_group_default_branch_protection(Gitlab::Access::BranchProtection.protected_after_initial_push)

      expect(result).to be false
    end

    it 'returns false when the group default protection is off' do
      set_group_default_branch_protection(Gitlab::Access::BranchProtection.protection_none)

      expect(result).to be false
    end

    it 'returns false when the group default protection is off even if the agent cannot push' do
      set_group_default_branch_protection(Gitlab::Access::BranchProtection.protection_none)
      project.add_reporter(agent)

      expect(result).to be false
    end

    it 'returns false when the agent is a maintainer, who can always make the initial push' do
      project.add_maintainer(agent)

      expect(result).to be false
    end

    it 'returns false when a protected rule for the future default branch lets the agent push' do
      protect_branch(project.default_branch_or_main, access_levels: developers_can_push)

      expect(result).to be false
    end
  end

  context 'when the default branch is protected but no duo/* branch rule exists' do
    before do
      protect_default_branch
    end

    it 'returns false' do
      expect(result).to be false
    end
  end

  context 'when the only duo rule is a narrower wildcard than duo/*' do
    before do
      protect_default_branch
      protect_branch('duo/fix/*', access_levels: developers_can_push)
    end

    it 'returns true' do
      expect(result).to be true
    end
  end

  context 'when the only agent-like rule is outside the duo/ prefix' do
    before do
      protect_default_branch
      protect_branch('duo-feature/*')
    end

    it 'returns false' do
      expect(result).to be false
    end
  end

  context 'when the agent can push to duo-developer-backup branches' do
    before do
      protect_default_branch
      protect_branch('duo-developer-backup/*', access_levels: developers_can_push)
    end

    it 'returns true when a duo/ rule exists' do
      protect_duo_namespace(access_levels: developers_can_push)

      expect(result).to be true
    end

    it 'returns false without a duo/ rule' do
      expect(result).to be false
    end
  end

  context 'when a duo/* branch rule exists but the default branch is not protected' do
    before do
      protect_duo_namespace(access_levels: developers_can_push)
    end

    it 'returns false' do
      expect(result).to be false
    end
  end

  context 'when the default branch is protected with "No one" allowed to push and a duo/* rule exists' do
    before do
      protect_default_branch
      protect_duo_namespace(access_levels: developers_can_push)
    end

    it 'returns true' do
      expect(result).to be true
    end

    it 'returns true when another non-duo/* branch is protected with "No one" allowed to push' do
      protect_branch('release/*')

      expect(result).to be true
    end
  end

  context 'when the agent cannot push to the duo/* rule' do
    before do
      protect_default_branch
      protect_duo_namespace(access_levels: ->(branch) {
        branch.push_access_levels.new(access_level: Gitlab::Access::MAINTAINER)
      })
    end

    it 'returns true because the rule exists' do
      expect(result).to be true
    end
  end

  context 'when the agent is a maintainer and can only push to duo/*' do
    before_all do
      project.add_maintainer(agent)
    end

    before do
      protect_default_branch
      protect_duo_namespace(access_levels: ->(branch) {
        branch.push_access_levels.new(access_level: Gitlab::Access::MAINTAINER)
      })
    end

    it 'returns true' do
      expect(result).to be true
    end
  end

  context 'when the agent can push to the protected default branch' do
    before do
      protect_default_branch(access_levels: developers_can_push)
      protect_duo_namespace(access_levels: developers_can_push)
    end

    it 'returns false' do
      expect(result).to be false
    end
  end

  context 'when protected branch rules are set on the group' do
    before do
      stub_licensed_features(protected_refs_for_users: true, group_protected_branches: true)
    end

    it 'returns false when a group rule lets the agent push to the default branch' do
      protect_default_branch
      protect_branch(default_branch, access_levels: developers_can_push, on_group: true)
      protect_duo_namespace(access_levels: developers_can_push)

      expect(result).to be false
    end

    it 'returns true when the duo/ rule is set on the group' do
      protect_default_branch
      protect_branch('duo/*', access_levels: developers_can_push, on_group: true)

      expect(result).to be true
    end
  end

  context 'when a custom role is allowed to push to the default branch' do
    let_it_be(:member_role) { create(:member_role, namespace: group) }

    before do
      stub_licensed_features(protected_refs_for_users: true, custom_roles: true)
      protect_default_branch(access_levels: ->(branch) {
        branch.push_access_levels.new(member_role: member_role)
      })
      protect_duo_namespace(access_levels: developers_can_push)
    end

    it 'returns false when the agent has the custom role' do
      project.members.find_by(user_id: agent.id).update!(member_role: member_role)

      expect_control_to_match_git(push_allowed: true)
    end

    it 'returns true when the agent does not have the custom role' do
      expect_control_to_match_git(push_allowed: false)
    end

    context 'when the agent has the custom role only through the group hierarchy' do
      let_it_be(:subgroup) { create(:group, parent: group) }
      let_it_be_with_reload(:project) { create(:project, :small_repo, namespace: subgroup) }
      let_it_be(:group_agent) { create(:user, :ai_service_account) }

      before_all do
        group.add_developer(group_agent).update!(member_role: member_role)
      end

      before do
        allow(::Ai::DuoWorkflow).to receive(:duo_agent_platform_available?).with(subgroup).and_return(true)
      end

      it 'returns false' do
        expect_control_to_match_git(push_allowed: true, account: group_agent)
      end

      it 'returns true when a project membership without the custom role takes precedence' do
        project.add_developer(group_agent)

        expect_control_to_match_git(push_allowed: false, account: group_agent)
      end
    end
  end

  context 'when instance admins are allowed to push to the default branch' do
    before do
      protect_default_branch(access_levels: ->(branch) {
        branch.push_access_levels.new(access_level: Gitlab::Access::ADMIN)
      })
      protect_duo_namespace(access_levels: developers_can_push)
    end

    it 'returns false when the agent is an admin' do
      User.find(agent.id).update!(admin: true)

      expect(result).to be false
    end

    it 'returns true when the agent is not an admin' do
      expect(result).to be true
    end
  end

  context 'when the agent account is blocked' do
    before do
      User.find(agent.id).block!
      protect_default_branch(access_levels: developers_can_push)
    end

    it 'returns not applicable' do
      expect(result).to be :not_applicable
    end
  end

  context 'when a deploy key is allowed to push to the default branch' do
    let_it_be(:trigger_account) { create(:service_account) }

    before_all do
      project.add_developer(trigger_account)
    end

    before do
      create(:ai_flow_trigger, project: project, user: trigger_account)
      protect_default_branch(access_levels: ->(branch) { branch.push_access_levels.new(deploy_key: deploy_key) })
      protect_duo_namespace(access_levels: developers_can_push)
    end

    context 'when an agent without composite identity owns the deploy key' do
      let(:deploy_key) { create(:deploy_key, user: trigger_account, write_access_to: project) }

      it 'returns false' do
        expect(result).to be false
      end
    end

    context 'when a composite agent owns the deploy key' do
      let(:deploy_key) { create(:deploy_key, user: agent, write_access_to: project) }

      it 'returns true, because Git refuses deploy keys of composite accounts without a linked human' do
        expect(result).to be true
      end
    end

    context 'when a human owns the deploy key' do
      let(:deploy_key) { create(:deploy_key, user: human_maintainer, write_access_to: project) }

      it 'returns true' do
        expect(result).to be true
      end
    end
  end

  context 'when loading the access levels of agents', :request_store do
    before do
      protect_default_branch(access_levels: ->(branch) {
        branch.push_access_levels.new(access_level: Gitlab::Access::MAINTAINER)
      })
      protect_duo_namespace(access_levels: developers_can_push)
    end

    def member_queries
      Gitlab::SafeRequestStore.clear!

      ActiveRecord::QueryRecorder.new { described_class.new(project).value }
        .log.count { |query| query.include?('FROM "members"') }
    end

    it 'does not look up member access once per agent' do
      control = member_queries
      create_list(:user, 2, :ai_service_account).each { |account| project.add_developer(account) }

      expect(member_queries).to eq(control)
    end
  end

  context 'when group and custom role levels are allowed to push to the default branch', :request_store do
    let_it_be(:invited_group) { create(:group) }
    let_it_be(:member_role) { create(:member_role, namespace: group) }

    before do
      stub_licensed_features(protected_refs_for_users: true, custom_roles: true)
      project.project_group_links.create!(group: invited_group, group_access: Gitlab::Access::DEVELOPER)
      protect_default_branch(access_levels: ->(branch) {
        branch.push_access_levels.new(group: invited_group)
        branch.push_access_levels.new(member_role: member_role)
      })
      protect_duo_namespace(access_levels: developers_can_push)
    end

    def evaluation_queries
      Gitlab::SafeRequestStore.clear!

      ActiveRecord::QueryRecorder.new { described_class.new(project).value }.count
    end

    it 'does not run queries per agent' do
      control = evaluation_queries
      create_list(:user, 2, :ai_service_account).each { |account| project.add_developer(account) }

      expect(evaluation_queries).to eq(control)
    end
  end

  context 'when a group is allowed to push to the default branch' do
    using RSpec::Parameterized::TableSyntax

    let_it_be(:invited_group) { create(:group) }

    where(:link_access, :agent_access, :push_allowed) do
      Gitlab::Access::DEVELOPER  | Gitlab::Access::DEVELOPER | true
      Gitlab::Access::MAINTAINER | Gitlab::Access::OWNER     | true
      Gitlab::Access::DEVELOPER  | Gitlab::Access::REPORTER  | false
      Gitlab::Access::REPORTER   | Gitlab::Access::DEVELOPER | false
    end

    with_them do
      before do
        invited_group.add_member(agent, agent_access)
        # A group push level can only be added while the link grants Developer, so the row's link role is set after.
        link = project.project_group_links.create!(group: invited_group, group_access: Gitlab::Access::DEVELOPER)
        protect_default_branch(access_levels: ->(branch) { branch.push_access_levels.new(group: invited_group) })
        protect_duo_namespace(access_levels: developers_can_push)
        link.update!(group_access: link_access)
      end

      it 'matches what Git allows' do
        expect_control_to_match_git(push_allowed: push_allowed)
      end
    end
  end

  context 'when the agent is directly authorized to push to the default branch' do
    before do
      protect_default_branch(access_levels: ->(branch) { branch.push_access_levels.new(user: agent) })
      protect_duo_namespace(access_levels: developers_can_push)
    end

    it 'returns false' do
      expect(result).to be false
    end
  end

  context 'when a non-agent user is authorized to push to the default branch' do
    before do
      protect_default_branch(access_levels: ->(branch) { branch.push_access_levels.new(user: human_maintainer) })
      protect_duo_namespace(access_levels: developers_can_push)
    end

    it 'returns true' do
      expect(result).to be true
    end
  end

  context 'when a group without the agent has push access to the default branch' do
    let_it_be(:invited_group) { create(:group) }

    before do
      project.project_group_links.create!(group: invited_group, group_access: Gitlab::Access::DEVELOPER)
      protect_default_branch(access_levels: ->(branch) { branch.push_access_levels.new(group: invited_group) })
      protect_duo_namespace(access_levels: developers_can_push)
    end

    it 'returns true' do
      expect(result).to be true
    end
  end

  context 'when the agent can push to a non-duo/* wildcard branch' do
    before do
      protect_default_branch
      protect_duo_namespace(access_levels: developers_can_push)
      protect_branch('feature/*', access_levels: developers_can_push)
    end

    it 'returns false' do
      expect(result).to be false
    end
  end

  context 'when the agent can push to a non-wildcard duo branch' do
    before do
      protect_default_branch
      protect_duo_namespace(access_levels: developers_can_push)
      protect_branch('duo/exact-branch', access_levels: developers_can_push)
    end

    it 'returns true' do
      expect(result).to be true
    end
  end

  context 'when a second agent account can push to the default branch' do
    let_it_be(:second_agent) { create(:user, :ai_service_account) }

    before_all do
      project.add_maintainer(second_agent)
    end

    before do
      protect_default_branch(access_levels: ->(branch) {
        branch.push_access_levels.new(access_level: Gitlab::Access::MAINTAINER)
      })
      protect_duo_namespace(access_levels: developers_can_push)
    end

    it 'returns false' do
      expect(result).to be false
    end
  end
end
