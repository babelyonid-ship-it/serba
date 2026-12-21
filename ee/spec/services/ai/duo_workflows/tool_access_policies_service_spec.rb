# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ai::DuoWorkflows::ToolAccessPoliciesService, feature_category: :duo_agent_platform do
  before do
    stub_feature_flags(duo_tool_governance_relaxed_defaults: false)
  end

  let_it_be(:group) { create(:group) }
  let_it_be(:project) { create(:project, group: group) }
  let_it_be(:other_group) { create(:group) }
  let_it_be(:user) { create(:user, developer_of: project) }

  let(:workflow) { create(:duo_workflows_workflow, user: user, project: project) }
  let(:mcp_config_service) { instance_double(Ai::DuoWorkflows::McpConfigService, preapproved_tool_names: []) }

  subject(:policies) do
    described_class.new(
      workflow: workflow,
      root_namespace: other_group,
      project: nil,
      environment: nil,
      mcp_config_service: mcp_config_service
    ).execute
  end

  context 'when the workflow has no container' do
    before do
      allow(workflow).to receive(:resource_parent).and_return(nil)
    end

    it { is_expected.to eq(allow: [], ask: [], deny: []) }
  end

  context 'when the surface is ungoverned' do
    let(:workflow) do
      create(:duo_workflows_workflow, user: user, project: project, execution_mode: :client,
        allow_agent_to_request_user: false)
    end

    before do
      allow(Ai::ToolRules::GovernanceSurface).to receive_messages(for: :ide, ungoverned?: true)
      allow(Ai::ToolRules::ResolutionService).to receive(:new)
        .with(namespace: group, surface: Ai::ToolRules::GovernanceSurface::LOCAL, project: project)
        .and_return(instance_double(Ai::ToolRules::ResolutionService,
          first_party_verdicts: { 'mcp__duo__review' => 'deny' }))
    end

    it 'returns empty lists with the first-party verdicts, and no approval_mode' do
      expect(policies).to eq(allow: [], ask: [], deny: [], first_party_tools: { 'mcp__duo__review' => 'deny' })
      expect(policies).not_to have_key(:approval_mode)
    end
  end

  context 'when the stored environment disagrees with the classification' do
    let(:workflow) do
      create(:duo_workflows_workflow, user: user, project: project, environment: environment,
        execution_mode: execution_mode)
    end

    before do
      create(:ai_tool_rule, namespace: group, tool_name: 'run_command', web_access: :deny, local_access: :allow)
    end

    context 'for a background run sent with a local environment' do
      let(:execution_mode) { :background }
      let(:environment) { :ide }
      let(:workflow) do
        create(:duo_workflows_workflow, user: user, project: project, environment: environment,
          execution_mode: execution_mode, allow_agent_to_request_user: false)
      end

      it 'resolves web rules, not ungoverned, with both governance flags off, and no approval_mode' do
        stub_feature_flags(duo_workflow_local_tool_governance: false, duo_workflow_background_tool_governance: false)

        expect(policies[:deny]).to include('run_command')
        expect(policies).not_to have_key(:approval_mode)
      end
    end

    context 'for a client run sent with a web environment' do
      let(:execution_mode) { :client }
      let(:environment) { :web }

      it 'resolves local rules' do
        expect(policies[:deny]).not_to include('run_command')
      end

      it 'is ungoverned when local governance is off, with no approval_mode' do
        stub_feature_flags(duo_workflow_local_tool_governance: false)

        expect(policies.values_at(:allow, :ask, :deny)).to all(be_empty)
        expect(policies).not_to have_key(:approval_mode)
      end

      context 'when the workflow cannot ask the user for approval' do
        let(:workflow) do
          create(:duo_workflows_workflow, user: user, project: project, environment: environment,
            execution_mode: execution_mode, allow_agent_to_request_user: false)
        end

        it 'still resolves local rules, not ungoverned' do
          expect(policies[:allow]).to include('run_command')
          expect(policies[:deny]).not_to include('run_command')
        end

        it 'omits approval_mode when local governance is off' do
          stub_feature_flags(duo_workflow_local_tool_governance: false)

          expect(policies).not_to have_key(:approval_mode)
        end
      end
    end
  end

  context 'when governance resolves a verdict' do
    before do
      allow(Ai::ToolRules::GovernanceSurface).to receive_messages(for: nil, ungoverned?: false)
    end

    it "resolves from the workflow's own container, not the requested root namespace" do
      expect(Ai::ToolRules::ResolutionService).to receive(:new)
        .with(namespace: group, surface: :web, project: project, user: user)
        .and_return(instance_double(Ai::ToolRules::ResolutionService, execute: ServiceResponse.success(payload: {
          pre_approved_tools: %w[get_issue], ask_tools: [], denied_tools: %w[run_command],
          first_party_tools: { 'mcp__duo__review' => 'ask' }
        })))

      expect(policies).to eq(
        allow: %w[get_issue], ask: [], deny: %w[run_command],
        first_party_tools: { 'mcp__duo__review' => 'ask' }, ceiling: true
      )
    end

    context "when the workflow's own rules fail to resolve" do
      before do
        allow(Ai::ToolRules::ResolutionService).to receive(:new)
          .with(namespace: group, surface: :web, project: project, user: user)
          .and_return(instance_double(Ai::ToolRules::ResolutionService,
            execute: ServiceResponse.error(message: 'failed')))
      end

      it 'raises instead of returning empty lists, which DWS reads as no governance' do
        expect { policies }.to raise_error(Ai::ToolRules::ResolutionService::UnresolvedError)
      end
    end

    context 'when the requested project fails to resolve' do
      let_it_be(:requested_project) { create(:project, group: group) }

      subject(:policies) do
        described_class.new(
          workflow: workflow,
          root_namespace: other_group,
          project: requested_project,
          environment: nil,
          mcp_config_service: mcp_config_service
        ).execute
      end

      it "keeps the workflow's own policy" do
        allow(Ai::ToolRules::ResolutionService).to receive(:new)
          .with(namespace: group, surface: :web, project: project, user: user)
          .and_return(instance_double(Ai::ToolRules::ResolutionService, execute: ServiceResponse.success(payload: {
            pre_approved_tools: %w[get_issue], ask_tools: [], denied_tools: %w[run_command], first_party_tools: {}
          })))
        allow(Ai::ToolRules::ResolutionService).to receive(:new)
          .with(namespace: group, surface: :web, project: requested_project, user: nil)
          .and_return(instance_double(Ai::ToolRules::ResolutionService,
            execute: ServiceResponse.error(message: 'failed')))

        expect(policies).to eq(
          allow: %w[get_issue], ask: [], deny: %w[run_command], first_party_tools: {}, ceiling: true
        )
      end
    end

    context 'when the acting user has a paying group and the request names another project',
      :saas_gitlab_com_subscriptions do
      let_it_be(:paying) { create(:group) }
      let_it_be(:requested_project) { create(:project, group: group) }

      let(:authorizer) { instance_double(Ai::UserAuthorizer, governing_namespace: paying) }

      subject(:policies) do
        described_class.new(
          workflow: workflow,
          root_namespace: other_group,
          project: requested_project,
          environment: nil,
          mcp_config_service: mcp_config_service
        ).execute
      end

      before do
        allow(Ai::UserAuthorizer).to receive(:for).and_call_original
        allow(Ai::UserAuthorizer).to receive(:for).with(user).and_return(authorizer)
        create(:ai_tool_rule, namespace: paying, tool_name: 'run_command', web_access: :deny)
        create(:ai_tool_rule, namespace: group, project: requested_project, tool_name: 'create_issue',
          web_access: :deny)
      end

      it "resolves the paying group once and still applies its rules", :aggregate_failures do
        expect(authorizer).to receive(:governing_namespace).with(group).once.and_return(paying)

        expect(policies[:deny]).to include('run_command', 'create_issue')
        expect(policies[:allow]).not_to include('run_command', 'create_issue')
      end
    end

    context 'without a workflow' do
      let_it_be(:subgroup) { create(:group, parent: group) }

      let(:request_namespace) { subgroup }

      subject(:policies) do
        described_class.new(
          workflow: nil,
          root_namespace: group,
          project: nil,
          environment: nil,
          mcp_config_service: mcp_config_service,
          request_namespace: request_namespace
        ).execute
      end

      before do
        stub_feature_flags(duo_workflow_governance_ceiling: subgroup)
        allow(Ai::ToolRules::ResolutionService).to receive(:new)
          .with(namespace: group, surface: :web, project: nil, user: nil)
          .and_return(instance_double(Ai::ToolRules::ResolutionService, execute: ServiceResponse.success(payload: {
            pre_approved_tools: [], ask_tools: [], denied_tools: [], first_party_tools: {}
          })))
      end

      it 'follows the request namespace for a subgroup rollout' do
        expect(policies).to include(ceiling: true)
      end

      context 'when the request names no namespace' do
        let(:request_namespace) { nil }

        it 'checks only the root namespace' do
          expect(policies).not_to have_key(:ceiling)
        end
      end
    end
  end

  describe 'a Slack assistant session' do
    let(:source_type) { :slack }
    let(:workflow) do
      create(:duo_workflows_workflow, user: user, project: project, environment: :ambient,
        workflow_definition: 'slack_assistant/v1', source_type: source_type, allow_agent_to_request_user: false)
    end

    subject(:policies) do
      described_class.new(
        workflow: workflow, root_namespace: group, project: nil, environment: nil,
        mcp_config_service: mcp_config_service
      ).execute
    end

    before do
      create(:ai_tool_rule, namespace: group, tool_name: 'create_issue', web_access: :deny,
        messaging_access: :allow)
      create(:ai_tool_rule, namespace: group, tool_name: 'update_issue', web_access: :deny)
    end

    it 'applies External surfaces for GitLab Duo rules and inherits Cloud access where unset', :aggregate_failures do
      expect(policies[:allow]).to include('create_issue')
      expect(policies[:deny]).not_to include('create_issue')
      expect(policies[:deny]).to include('update_issue')
      expect(policies).not_to have_key(:approval_mode)
    end

    context 'when the duo_tool_governance_messaging_surface flag is disabled' do
      before do
        stub_feature_flags(duo_tool_governance_messaging_surface: false)
      end

      it 'applies Cloud access, as before', :aggregate_failures do
        expect(policies[:deny]).to include('create_issue', 'update_issue')
        expect(policies[:allow]).not_to include('create_issue')
      end
    end

    context 'when a client-sourced session names the Slack assistant flow' do
      let(:source_type) { :web_chat }

      it 'applies Cloud access' do
        expect(policies[:deny]).to include('create_issue')
      end
    end
  end

  describe 'the promote list' do
    let_it_be_with_reload(:local_group) { create(:group) }
    let_it_be_with_reload(:local_project) { create(:project, group: local_group) }
    let_it_be_with_reload(:sibling_project) { create(:project, group: local_group) }

    let(:environment) { :ide }
    let(:workflow) { create(:duo_workflows_workflow, user: user, project: local_project, environment: environment) }
    let(:requested_project) { nil }

    subject(:policies) do
      described_class.new(
        workflow: workflow,
        root_namespace: local_group,
        project: requested_project,
        environment: nil,
        mcp_config_service: mcp_config_service
      ).execute
    end

    before do
      local_project.project_setting.update!(duo_auto_mode_enabled: true)
    end

    it 'signs the tools left at a default of ask' do
      expect(policies[:promote]).to include('run_command', 'run_tests', 'run_git_command', 'create_issue')
    end

    it 'signs the local file write tools as allowed, not promoted', :aggregate_failures do
      file_tools = %w[create_file_with_contents edit_file mkdir]

      expect(policies[:allow]).to include(*file_tools)
      expect(policies[:promote]).not_to include(*file_tools)
    end

    it 'shares no name with any other list', :aggregate_failures do
      stub_feature_flags(duo_cli_first_party_tools: local_group)
      create(:ai_tool_rule, namespace: local_group, tool_name: 'run_git_command', local_access: :ask)
      create(:ai_tool_rule, namespace: local_group, tool_name: 'mkdir', local_access: :deny)
      create(:ai_tool_rule, namespace: local_group, tool_name: 'create_issue', local_access: :allow)

      expect(policies[:promote]).not_to be_empty
      expect(policies[:promote]).not_to include('run_git_command', 'mkdir', 'create_issue')
      expect(policies[:promote] & policies[:allow]).to be_empty
      expect(policies[:promote] & policies[:ask]).to be_empty
      expect(policies[:promote] & policies[:deny]).to be_empty
      expect(policies[:promote] & policies[:first_party_tools].keys).to be_empty
    end

    context 'when MCP pre-approves a default ask' do
      let(:mcp_config_service) do
        instance_double(Ai::DuoWorkflows::McpConfigService, preapproved_tool_names: %w[run_command])
      end

      it 'keeps it in allow only', :aggregate_failures do
        expect(policies[:allow]).to include('run_command')
        expect(policies[:promote]).not_to include('run_command')
      end
    end

    context 'when a consenting requested project allows a tool' do
      let(:requested_project) { sibling_project }

      before do
        sibling_project.project_setting.update!(duo_auto_mode_enabled: true)
        create(:ai_tool_rule, namespace: local_group, project: sibling_project, tool_name: 'run_command',
          local_access: :allow)
      end

      it 'neither pre-approves nor promotes it', :aggregate_failures do
        expect(policies[:allow]).not_to include('run_command')
        expect(policies[:promote]).to include('run_tests')
        expect(policies[:promote]).not_to include('run_command')
      end
    end

    context 'when the workflow runs in a group' do
      let(:workflow) do
        create(:duo_workflows_workflow, user: user, project: nil, namespace: local_group, environment: environment)
      end

      it 'omits the list without the group consent' do
        local_group.namespace_settings.update!(duo_auto_mode_enabled: false)

        expect(policies).not_to have_key(:promote)
      end

      it 'signs the list with the group consent' do
        local_group.namespace_settings.update!(duo_auto_mode_enabled: true)

        expect(policies[:promote]).to include('run_command')
      end
    end

    context 'on a web surface' do
      let(:environment) { :web }

      it { is_expected.not_to have_key(:promote) }
    end

    # How the language server and the Duo CLI create their sessions.
    context 'for a client-executed session' do
      let(:workflow) do
        create(:duo_workflows_workflow, user: user, project: local_project, environment: environment,
          execution_mode: :client)
      end

      it 'signs the list for an ide session' do
        expect(policies[:promote]).to include('run_command')
      end

      context 'with a non-local environment' do
        let(:environment) { :web }

        it 'resolves local rules but omits the list', :aggregate_failures do
          create(:ai_tool_rule, namespace: local_group, tool_name: 'run_command', web_access: :deny,
            local_access: :allow)

          expect(policies[:deny]).not_to include('run_command')
          expect(policies).not_to have_key(:promote)
        end
      end
    end

    context 'without a workflow' do
      before do
        local_group.namespace_settings.update!(duo_auto_mode_enabled: true)
      end

      it 'omits the list', :aggregate_failures do
        policies = described_class.new(
          workflow: nil, root_namespace: local_group, project: local_project, environment: 'ide',
          mcp_config_service: mcp_config_service
        ).execute

        expect(policies[:allow]).to be_present
        expect(policies).not_to have_key(:promote)
      end
    end
  end

  describe 'the dontAsk bridge for a session that cannot ask the user for approval' do
    let_it_be_with_reload(:local_group) { create(:group) }
    let_it_be_with_reload(:local_project) { create(:project, group: local_group) }

    let(:workflow) do
      create(:duo_workflows_workflow, user: user, project: local_project, environment: :ide,
        execution_mode: :client, allow_agent_to_request_user: false)
    end

    let(:requested_project) { nil }

    subject(:policies) do
      described_class.new(
        workflow: workflow, root_namespace: local_group, project: requested_project,
        environment: nil, mcp_config_service: mcp_config_service
      ).execute
    end

    context 'when the project consented to auto mode' do
      before do
        local_project.project_setting.update!(duo_auto_mode_enabled: true)
      end

      it 'allows the tools left at a default of ask, same as auto mode would', :aggregate_failures do
        expect(policies[:allow]).to include('run_command', 'edit_file', 'run_git_command', 'create_issue')
        expect(policies[:ask]).to be_empty
      end

      it 'signs approval_mode dont_ask so DWS denies instead of halting on a tool left totally unlisted' do
        expect(policies[:approval_mode]).to eq('dont_ask')
      end

      it 'does not also promote them, since the client here never reads promote' do
        expect(policies).not_to have_key(:promote)
      end

      it 'keeps an explicit admin Ask rule in ask, not allow' do
        create(:ai_tool_rule, namespace: local_group, tool_name: 'run_git_command', local_access: :ask)

        expect(policies[:ask]).to include('run_git_command')
        expect(policies[:allow]).not_to include('run_git_command')
      end

      it 'keeps an explicit admin Deny rule denied' do
        create(:ai_tool_rule, namespace: local_group, tool_name: 'mkdir', local_access: :deny)

        expect(policies[:deny]).to include('mkdir')
        expect(policies[:allow]).not_to include('mkdir')
      end
    end

    context 'when the project has not consented to auto mode #security' do
      before do
        local_project.project_setting.update!(duo_auto_mode_enabled: false)
      end

      it 'denies the tools left at a default of ask instead of leaving the session ungoverned',
        :aggregate_failures do
        expect(policies[:deny]).to include('run_command', 'run_tests', 'run_git_command', 'create_issue')
        expect(policies[:allow]).not_to include('run_command', 'run_tests', 'run_git_command', 'create_issue')
        expect(policies[:allow]).to include('edit_file')
      end

      it 'still signs approval_mode dont_ask, since DWS must deny rather than halt either way' do
        expect(policies[:approval_mode]).to eq('dont_ask')
      end
    end

    context 'when the workflow runs in a group' do
      let(:workflow) do
        create(:duo_workflows_workflow, user: user, project: nil, namespace: local_group, environment: :ide,
          execution_mode: :client, allow_agent_to_request_user: false)
      end

      before do
        local_group.namespace_settings.update!(duo_auto_mode_enabled: true)
        allow(Gitlab::AppLogger).to receive(:info).and_call_original
      end

      it 'uses the group consent and logs the bridge without a project', :aggregate_failures do
        expect(policies[:allow]).to include('run_command')
        expect(Gitlab::AppLogger).to have_received(:info).with(hash_including(
          'message' => 'Applied the cant-ask-user tool access bridge',
          ::Labkit::Fields::GL_ROOT_NAMESPACE_ID.to_s => local_group.id,
          ::Labkit::Fields::GL_ORGANIZATION_ID => workflow.organization_id,
          ::Labkit::Fields::GL_PROJECT_ID.to_s => nil,
          'consented' => true,
          'moved_to' => 'allow',
          'moved_tools' => include('run_command')
        ))
      end
    end

    context 'when every tool already has a rule' do
      before do
        allow(Gitlab::AppLogger).to receive(:info).and_call_original
        allow_next_instance_of(Ai::ToolRules::ResolutionService) do |service|
          allow(service).to receive(:execute).and_return(ServiceResponse.success(payload: {
            pre_approved_tools: %w[read_file], ask_tools: [], denied_tools: %w[run_command],
            first_party_tools: {}, default_ask_tools: %w[read_file run_command]
          }))
        end
      end

      it 'leaves the lists as they are and does not log the bridge', :aggregate_failures do
        expect(policies[:allow]).to include('read_file')
        expect(policies[:deny]).to eq(%w[run_command])
        expect(policies[:approval_mode]).to eq('dont_ask')
        expect(Gitlab::AppLogger).not_to have_received(:info)
          .with(hash_including('message' => 'Applied the cant-ask-user tool access bridge'))
      end
    end

    context 'when the session has no recorded execution mode #security' do
      let(:workflow) do
        create(:duo_workflows_workflow, user: user, project: local_project, environment: :ide,
          allow_agent_to_request_user: false)
      end

      before do
        local_project.project_setting.update!(duo_auto_mode_enabled: true)
      end

      it 'does not apply the bridge or sign approval_mode, so DWS keeps halting', :aggregate_failures do
        expect(policies[:allow]).not_to include('run_command')
        expect(policies[:deny]).not_to include('run_command')
        expect(policies).not_to have_key(:approval_mode)
      end
    end

    context 'when the requested project has not also consented' do
      let_it_be(:sibling_project) { create(:project, group: local_group) }

      let(:requested_project) { sibling_project }

      before do
        local_project.project_setting.update!(duo_auto_mode_enabled: true)
        sibling_project.project_setting.update!(duo_auto_mode_enabled: false)
      end

      it 'denies rather than allows, the same consent gate promotion uses' do
        expect(policies[:deny]).to include('run_command')
      end
    end

    context 'when allow_agent_to_request_user is nil' do
      before do
        allow(workflow).to receive(:allow_agent_to_request_user).and_return(nil)
        local_project.project_setting.update!(duo_auto_mode_enabled: false)
      end

      it 'is treated as governed with prompts, not the cant-ask bridge' do
        expect(policies[:allow]).not_to include('run_command')
        expect(policies[:deny]).not_to include('run_command')
      end

      it 'omits approval_mode, since this session can ask' do
        expect(policies).not_to have_key(:approval_mode)
      end
    end

    context 'when the surface is not local even though the workflow cannot ask' do
      let(:workflow) do
        create(:duo_workflows_workflow, user: user, project: local_project, environment: :web,
          allow_agent_to_request_user: false)
      end

      it 'does not apply the bridge outside a local surface' do
        local_project.project_setting.update!(duo_auto_mode_enabled: false)

        expect(policies[:allow]).not_to include('run_command')
        expect(policies[:deny]).not_to include('run_command')
      end

      it 'omits approval_mode, since the bridge only applies on a local surface' do
        local_project.project_setting.update!(duo_auto_mode_enabled: false)

        expect(policies).not_to have_key(:approval_mode)
      end
    end

    context 'on a local surface AutoModePromotion::SURFACES does not promote, even when consented' do
      where(environment: [:chat, :chat_partial, :web])

      with_them do
        let(:workflow) do
          create(:duo_workflows_workflow, user: user, project: local_project, environment: environment,
            execution_mode: :client, allow_agent_to_request_user: false)
        end

        it 'denies the tools left at a default of ask instead of allowing them', :aggregate_failures do
          local_project.project_setting.update!(duo_auto_mode_enabled: true)

          expect(policies[:deny]).to include('run_command', 'run_tests', 'run_git_command', 'create_issue')
          expect(policies[:allow]).not_to include('run_command', 'run_tests', 'run_git_command', 'create_issue')
        end

        it 'still signs approval_mode dont_ask, even though this surface never promotes' do
          local_project.project_setting.update!(duo_auto_mode_enabled: true)

          expect(policies[:approval_mode]).to eq('dont_ask')
        end
      end
    end

    context 'when there is no workflow at all' do
      def policies_without_a_workflow
        described_class.new(
          workflow: nil, root_namespace: local_group, project: local_project, environment: 'ide',
          mcp_config_service: mcp_config_service
        ).execute
      end

      it 'resolves governed with prompts when no workflow made a claim, and the project consented' do
        local_project.project_setting.update!(duo_auto_mode_enabled: true)

        expect(policies_without_a_workflow[:allow]).not_to include('run_command')
        expect(policies_without_a_workflow[:deny]).not_to include('run_command')
      end

      it 'resolves governed with prompts when no workflow made a claim, and the project did not consent' do
        local_project.project_setting.update!(duo_auto_mode_enabled: false)

        expect(policies_without_a_workflow[:allow]).not_to include('run_command')
        expect(policies_without_a_workflow[:deny]).not_to include('run_command')
      end
    end
  end

  context 'when an Orbit direct tool has a deny rule' do
    let(:workflow) do
      create(:duo_workflows_workflow, user: user, project: project, environment: :web, execution_mode: :background)
    end

    let(:mcp_config_service) do
      instance_double(
        Ai::DuoWorkflows::McpConfigService,
        preapproved_tool_names: %w[orbit_get_orbit_context]
      )
    end

    before do
      create(:ai_tool_rule, namespace: group, tool_name: 'get_orbit_context', web_access: :deny)
    end

    it 'denies both served spellings and strips orbit_ spelling from allow', :aggregate_failures do
      expect(policies[:deny]).to include('gitlab_get_orbit_context', 'orbit_get_orbit_context')
      expect(policies[:allow]).not_to include('orbit_get_orbit_context')
    end
  end

  context 'without a workflow' do
    subject(:policies) do
      described_class.new(
        workflow: nil, root_namespace: group, project: project, environment: nil,
        mcp_config_service: mcp_config_service, user: user
      ).execute
    end

    it 'resolves governance for the requesting user' do
      expect(Ai::ToolRules::ResolutionService).to receive(:new).with(hash_including(user: user)).and_call_original

      policies
    end
  end
end
