# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Security::SecurityOrchestrationPolicies::PolicyStore::AiToolCallSnapshotService, :policy_store,
  feature_category: :security_policy_management do
  include_context 'with policy store service authorization'
  include_context 'with policy store group containers'

  let_it_be(:subgroup) { create(:group, parent: group, organization: organization) }
  let_it_be(:sibling_subgroup) { create(:group, parent: group, organization: organization) }
  let_it_be(:project) { create(:project, group: subgroup, organization: organization) }
  let_it_be(:other_project) { create(:project, group: subgroup, organization: organization) }
  let_it_be(:project_developer) { create(:user, developer_of: project) }
  let_it_be(:project_guest) { create(:user, guest_of: project) }

  let(:current_user) { project_developer }
  let(:delete_patterns) { ['(^|[;&|]\s*)glab\s+ci\s+delete(\s|$)'] }
  let(:tool_call_rule) do
    { type: 'ai_tool_call_control', value: { target: 'command', blocked_patterns: delete_patterns } }
  end

  let(:block_action) { { type: 'block', value: { message: 'Pipelines are kept for audit.' } } }

  subject(:result) { described_class.new(project: project, current_user: current_user).execute }

  before do
    stub_feature_flags(policy_store_on_policy_platform: false)
  end

  def create_tool_call_policy(namespace:, name:, rules: [tool_call_rule], actions: [block_action], **attributes)
    create_policy(
      organization_id: organization.id, namespace_id: namespace&.id, name: name,
      trigger_type: 'ai_agent.before_tool_call', rules: rules, actions: actions, mode: 'enforce',
      **attributes
    )
  end

  describe '#execute' do
    it 'compiles the policies of the project hierarchy into patterns', :aggregate_failures, :freeze_time do
      policy = create_tool_call_policy(namespace: subgroup, name: 'Keep pipelines')

      expect(result).to be_success
      expect(result.payload).to eq(
        schema_version: 2,
        generated_at: Time.current.utc.iso8601,
        project: { id: project.id, full_path: project.full_path },
        policies: [{
          id: policy.id, version: policy.version, name: 'Keep pipelines', mode: 'enforce',
          action: 'block', message: 'Pipelines are kept for audit.',
          rules: [{ rule_index: 0, target: 'command', blocked_patterns: delete_patterns }]
        }],
        skipped_rules: []
      )
    end

    it "includes ancestor and organization-wide policies, but not another group's" do
      create_tool_call_policy(namespace: group, name: 'Group policy')
      create_tool_call_policy(namespace: nil, name: 'Organization policy')
      create_tool_call_policy(namespace: sibling_subgroup, name: 'Sibling policy')
      create_tool_call_policy(namespace: other_group, name: 'Other group policy')

      expect(result.payload[:policies].pluck(:name)).to contain_exactly('Group policy', 'Organization policy')
    end

    it 'leaves out policies of other triggers' do
      create_policy(
        organization_id: organization.id, namespace_id: subgroup.id, name: 'Settings policy',
        trigger_type: 'project.before_settings_update'
      )

      expect(result.payload[:policies]).to be_empty
    end

    context 'with file and MCP rules' do
      let(:file_rule) do
        { type: 'ai_tool_call_control',
          value: { target: 'file', operations: %w[read], path_patterns: ['(^|/)\.env$'] } }
      end

      let(:mcp_rule) do
        { type: 'ai_tool_call_control',
          value: { target: 'mcp', server_patterns: ['postgres'], input_patterns: ['(?i)\bdrop\s+table\b'] } }
      end

      it "carries only the fields of each rule's target" do
        create_tool_call_policy(namespace: subgroup, name: 'Files and databases', rules: [file_rule, mcp_rule])

        expect(result.payload[:policies].sole[:rules]).to eq([
          { rule_index: 0, target: 'file', operations: %w[read], path_patterns: ['(^|/)\.env$'] },
          { rule_index: 1, target: 'mcp', server_patterns: ['postgres'], input_patterns: ['(?i)\bdrop\s+table\b'] }
        ])
      end
    end

    context 'with patterns the rule program leaves out' do
      it 'cleans the fields as the rule program does', :aggregate_failures do
        create_tool_call_policy(
          namespace: subgroup, name: 'Untidy',
          rules: [
            { type: 'ai_tool_call_control', value: { target: 'command', blocked_patterns: ['', 7, *delete_patterns] } },
            { type: 'ai_tool_call_control',
              value: { target: 'mcp', server_patterns: ['postgres'], tool_patterns: [], input_patterns: [' '] } }
          ]
        )

        expect(result.payload[:policies].sole[:rules]).to eq([
          { rule_index: 0, target: 'command', blocked_patterns: delete_patterns },
          { rule_index: 1, target: 'mcp', server_patterns: ['postgres'] }
        ])
      end
    end

    describe 'the deciding action' do
      let(:ask_action) { { type: 'ask_user', value: { message: 'Confirm the deletion.' } } }

      def policy_payload_for(actions:)
        policy = create_tool_call_policy(namespace: subgroup, name: 'Deletions', actions: actions)

        result.payload[:policies].find { |compiled| compiled[:id] == policy.id }
      end

      it 'is ask_user, with its message, for a policy that asks' do
        expect(policy_payload_for(actions: [ask_action])).to include(
          action: 'ask_user', message: 'Confirm the deletion.'
        )
      end

      it 'is block when a policy both blocks and asks' do
        expect(policy_payload_for(actions: [ask_action, block_action])).to include(
          action: 'block', message: 'Pipelines are kept for audit.'
        )
      end

      it "falls back to the gate's wording when the block action has no message" do
        expect(policy_payload_for(actions: [{ type: 'block', value: {} }])).to include(
          action: 'block', message: "Blocked by policy 'Deletions'"
        )
      end

      it "falls back to the gate's ask wording when the ask_user action has no message" do
        expect(policy_payload_for(actions: [{ type: 'ask_user', value: {} }])).to include(
          action: 'ask_user', message: "Policy 'Deletions' asks you to confirm this tool call"
        )
      end

      it 'leaves out a policy with no block or ask_user action, without reporting its rules' do
        policy_payload_for(actions: [])

        expect(result.payload).to include(policies: [], skipped_rules: [])
      end

      it 'leaves out a policy that is not in enforce mode' do
        create_tool_call_policy(namespace: subgroup, name: 'Warns')
        allow(::Govern::PolicyEngine::PolicySet).to receive(:for).and_wrap_original do |original, **args|
          original.call(**args).map { |policy| policy.merge(mode: 'warn') }
        end

        expect(result.payload[:policies]).to be_empty
      end
    end

    context 'when a policy mixes a tool-call rule with a custom rule' do
      let(:custom_rule) { { type: 'custom', value: "package governance\n" } }

      it 'compiles the tool-call rule and reports the custom one as skipped', :aggregate_failures do
        policy = create_tool_call_policy(namespace: subgroup, name: 'Mixed', rules: [custom_rule, tool_call_rule])

        expect(result.payload[:policies].sole[:rules]).to contain_exactly(
          { rule_index: 1, target: 'command', blocked_patterns: delete_patterns }
        )
        expect(result.payload[:skipped_rules]).to contain_exactly(
          { policy_id: policy.id, rule_index: 0, type: 'custom' }
        )
      end
    end

    context 'when a policy has only custom rules' do
      it 'leaves the policy out and reports its rules as skipped', :aggregate_failures do
        policy = create_tool_call_policy(
          namespace: subgroup, name: 'Custom only', rules: [{ type: 'custom', value: "package governance\n" }]
        )

        expect(result.payload[:policies]).to be_empty
        expect(result.payload[:skipped_rules]).to contain_exactly(
          { policy_id: policy.id, rule_index: 0, type: 'custom' }
        )
      end
    end

    context 'when more policies apply than one page holds' do
      before do
        stub_const('Govern::PolicyEngine::PolicySet::EVALUATION_LIMIT', 1)
        create_tool_call_policy(namespace: subgroup, name: 'First')
        create_tool_call_policy(namespace: subgroup, name: 'Second')
      end

      it 'returns an unprocessable error rather than a partial snapshot', :aggregate_failures do
        expect(result).to be_error
        expect(result.reason).to eq(:unprocessable)
      end
    end

    describe 'scope' do
      it 'keeps a policy whose scope includes the project' do
        create_tool_call_policy(
          namespace: subgroup, name: 'Scoped in', policy_scope: { projects: { including: [{ id: project.id }] } }
        )

        expect(result.payload[:policies].pluck(:name)).to contain_exactly('Scoped in')
      end

      it 'leaves out a policy whose scope excludes the project' do
        create_tool_call_policy(
          namespace: subgroup, name: 'Scoped out', policy_scope: { projects: { including: [{ id: other_project.id }] } }
        )
        create_tool_call_policy(namespace: subgroup, name: 'Unscoped')

        expect(result.payload[:policies].pluck(:name)).to contain_exactly('Unscoped')
      end

      it 'keeps a policy with a hand-written scope, whatever the scope reads', :aggregate_failures do
        create_tool_call_policy(
          namespace: subgroup, name: 'Shell commands only',
          scope_rego: "package gitlab.scope\n\ndefault applies := false\n\n" \
            "applies if {\n\tinput.tool.facet == \"command\"\n}\n"
        )
        create_tool_call_policy(
          namespace: subgroup, name: 'Another project only',
          scope_rego: "package gitlab.scope\n\ndefault applies := false\n\n" \
            "applies if {\n\tinput.project.id == #{other_project.id}\n}\n"
        )

        expect(result.payload[:policies].pluck(:name)).to contain_exactly('Shell commands only', 'Another project only')
      end

      context 'when the engine cannot decide the scope' do
        let(:engine) { Gitlab::Glaz.govern_policy_engine }

        def create_scoped_policy(name)
          create_tool_call_policy(
            namespace: subgroup, name: name, policy_scope: { projects: { including: [{ id: other_project.id }] } }
          )
        end

        it 'keeps a policy whose scope might apply or failed to evaluate' do
          might_apply = create_scoped_policy('Might apply')
          failed = create_scoped_policy('Failed')
          allow(engine).to receive(:list_policies).and_return(policies: [
            { policy_id: might_apply.id, applicability: 'might_apply', missing_dimensions: [], error: nil },
            { policy_id: failed.id, applicability: nil, missing_dimensions: [], error: 'evaluation failed' }
          ])

          expect(result.payload[:policies].pluck(:name)).to contain_exactly('Might apply', 'Failed')
        end

        it 'keeps every policy and tracks the error when the engine raises', :aggregate_failures do
          create_scoped_policy('Scoped')
          error = RuntimeError.new('engine unavailable')
          allow(engine).to receive(:list_policies).and_raise(error)
          expect(Gitlab::ErrorTracking).to receive(:track_exception)
            .with(error, project_id: project.id, trigger: 'ai_agent.before_tool_call')

          expect(result.payload[:policies].pluck(:name)).to contain_exactly('Scoped')
        end
      end
    end

    it 'does not call the engine when no policy applies' do
      expect(Gitlab::Glaz.govern_policy_engine).not_to receive(:list_policies)

      expect(result.payload).to include(policies: [], skipped_rules: [])
    end

    context 'in the default organization on GitLab.com', :saas_policy_store_default_organization_isolation do
      include_context 'with the default organization as the policy store container'

      let_it_be(:default_organization_project) do
        create(:project, group: default_organization_group, organization: default_organization)
      end

      let_it_be(:default_organization_developer) { create(:user, developer_of: default_organization_project) }

      subject(:result) do
        described_class.new(project: default_organization_project, current_user: default_organization_developer)
          .execute
      end

      it 'leaves out the organization-wide policies, which stay hidden from tenants' do
        create_policy(
          organization_id: default_organization.id, namespace_id: nil, name: 'Organization policy',
          trigger_type: 'ai_agent.before_tool_call', rules: [tool_call_rule], actions: [block_action], mode: 'enforce'
        )
        create_policy(
          organization_id: default_organization.id, namespace_id: default_organization_group.id, name: 'Group policy',
          trigger_type: 'ai_agent.before_tool_call', rules: [tool_call_rule], actions: [block_action], mode: 'enforce'
        )

        expect(result.payload[:policies].pluck(:name)).to contain_exactly('Group policy')
      end
    end

    context 'when the policy store experiment is not active' do
      before do
        stub_application_setting(policy_store_experiment_enabled: false)
      end

      it 'returns a forbidden error without reading policies', :aggregate_failures do
        expect(Govern::PolicyEngine::PolicySet).not_to receive(:for)

        expect(result).to be_error
        expect(result.reason).to eq(:forbidden)
      end
    end

    context 'when ai_agent_tool_call_policies is enabled only for the top-level group' do
      before do
        stub_feature_flags(ai_agent_tool_call_policies: group)
      end

      it 'compiles the policies' do
        create_tool_call_policy(namespace: subgroup, name: 'Keep pipelines')

        expect(result.payload[:policies].pluck(:name)).to contain_exactly('Keep pipelines')
      end
    end

    context 'when policy-platform serves the policies' do
      before do
        stub_feature_flags(policy_store_on_policy_platform: true)
      end

      it 'returns an empty snapshot, because policy-platform holds no tool-call policy', :aggregate_failures do
        create_tool_call_policy(namespace: subgroup, name: 'Keep pipelines')
        expect(Govern::PolicyPlatform).not_to receive(:client)

        expect(result).to be_success
        expect(result.payload).to include(policies: [], skipped_rules: [])
      end
    end

    context 'when ai_agent_tool_call_policies is disabled' do
      before do
        stub_feature_flags(ai_agent_tool_call_policies: false)
      end

      it 'returns an empty snapshot, so a harness stops blocking', :aggregate_failures do
        create_tool_call_policy(namespace: subgroup, name: 'Keep pipelines')
        expect(Govern::PolicyEngine::PolicySet).not_to receive(:for)

        expect(result).to be_success
        expect(result.payload).to include(policies: [], skipped_rules: [])
      end
    end

    context 'when a policy cannot be loaded' do
      it 'returns an engine error and tracks it', :aggregate_failures do
        error = Govern::PolicyEngine::PolicySet::InvalidPolicy.new('policy 1: invalid rules')
        allow(Govern::PolicyEngine::PolicySet).to receive(:for).and_raise(error)
        expect(Gitlab::ErrorTracking).to receive(:track_exception)
          .with(error, organization_id: project.organization_id, project_id: project.id)

        expect(result).to be_error
        expect(result.reason).to eq(:engine_error)
      end
    end

    context 'when the user is a project guest' do
      let(:current_user) { project_guest }

      it 'returns a forbidden error', :aggregate_failures do
        expect(result).to be_error
        expect(result.reason).to eq(:forbidden)
      end
    end
  end
end
