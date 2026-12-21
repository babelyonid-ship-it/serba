# frozen_string_literal: true

require 'spec_helper'

RSpec.describe ComplianceManagement::Projects::AiViolationDetectors::DeleteToolsRequireApprovalDetector,
  feature_category: :compliance_management do
  let_it_be(:group) { create(:group) }
  let_it_be(:project) { create(:project, group: group) }
  let_it_be(:workflow) { create(:duo_workflows_workflow, project: project) }
  let_it_be(:framework) { create(:compliance_framework, namespace: group) }
  let_it_be(:requirement) { create(:compliance_requirement, namespace: group, framework: framework) }
  let_it_be(:control) do
    create(:compliance_requirements_control, compliance_requirement: requirement,
      name: 'delete_tools_require_approval',
      expression: { operator: '=', field: 'delete_tools_require_approval', value: true }.to_json)
  end

  let(:event_name) { 'ai_tool_invoked' }
  let(:details) { { 'tool_name' => 'run_command', 'approval_source' => 'preapproved_config' } }
  let(:workflow_id) { workflow.id }
  let(:ai_governance_session_id) { nil }
  let(:audit_event) do
    AuditEvents::AiAuditEvent.new(
      cloud_event_id: SecureRandom.uuid,
      event_name: event_name,
      created_at: Time.current,
      author_id: workflow.user_id,
      project_id: project.id,
      workflow_id: workflow_id,
      ai_governance_session_id: ai_governance_session_id,
      details: details
    )
  end

  subject(:detect_violations) { described_class.new(project, control, audit_event).detect_violations }

  describe '.candidate?' do
    it 'is true for a tool call that configuration let run' do
      expect(described_class.candidate?(audit_event)).to be(true)
    end

    where(approval_source: %w[user_explicit pretooluse_hook session_approval auto_mode preapproved_subcommands
      unknown(9)] + [nil])

    with_them do
      let(:details) { { 'tool_name' => 'run_command', 'approval_source' => approval_source } }

      it 'is false' do
        expect(described_class.candidate?(audit_event)).to be(false)
      end
    end

    context 'for another event' do
      let(:event_name) { 'ai_tool_response_received' }

      it 'is false' do
        expect(described_class.candidate?(audit_event)).to be(false)
      end
    end

    context 'for a call in a session the GitLab CLI synced' do
      let(:workflow_id) { nil }
      let(:ai_governance_session_id) { 1 }

      it 'is false for a tool name alone, even a Delete-category Duo one' do
        expect(described_class.candidate?(audit_event)).to be(false)
      end

      context 'when it is a call to a GitLab MCP server tool' do
        where(tool_name: %w[mcp__GitLab__accept_merge_request mcp__claude_ai_GitLab__get_merge_request])

        with_them do
          let(:details) { { 'tool_name' => tool_name, 'approval_source' => 'preapproved_config' } }

          it 'is true' do
            expect(described_class.candidate?(audit_event)).to be(true)
          end
        end
      end

      context 'when it is a call to another MCP server tool' do
        let(:details) do
          { 'tool_name' => 'mcp__jira__accept_merge_request', 'approval_source' => 'preapproved_config' }
        end

        it 'is false' do
          expect(described_class.candidate?(audit_event)).to be(false)
        end
      end

      context 'when GitLab found at ingest that its command deletes something' do
        let(:details) do
          { 'tool_name' => 'Bash', 'approval_source' => 'preapproved_config', 'destructive_command' => true }
        end

        it 'is true' do
          expect(described_class.candidate?(audit_event)).to be(true)
        end
      end

      context 'when Claude Code allowed each command of the shell call without asking' do
        where(:destructive_command, :result) do
          [[true, true], [false, false], [nil, false]]
        end

        with_them do
          let(:details) do
            { 'tool_name' => 'Bash', 'approval_source' => 'preapproved_subcommands',
              'destructive_command' => destructive_command }.compact
          end

          it 'counts only a command that deletes something' do
            expect(described_class.candidate?(audit_event)).to be(result)
          end
        end

        context 'for a GitLab MCP server tool' do
          let(:details) do
            { 'tool_name' => 'mcp__GitLab__accept_merge_request', 'approval_source' => 'preapproved_subcommands' }
          end

          it 'is false' do
            expect(described_class.candidate?(audit_event)).to be(false)
          end
        end
      end
    end

    context 'for a call in neither a workflow nor a session' do
      let(:workflow_id) { nil }

      it 'is false' do
        expect(described_class.candidate?(audit_event)).to be(false)
      end
    end

    context 'without a tool name' do
      let(:details) { { 'approval_source' => 'preapproved_config' } }

      it 'is false' do
        expect(described_class.candidate?(audit_event)).to be(false)
      end
    end

    context 'with symbol keys in the details' do
      let(:details) { { tool_name: 'run_command', approval_source: 'preapproved_config' } }

      it 'is true' do
        expect(described_class.candidate?(audit_event)).to be(true)
      end
    end

    context 'when the tool name is not a string' do
      where(tool_name: [123, %w[run_command], { 'name' => 'run_command' }])

      with_them do
        let(:details) { { 'tool_name' => tool_name, 'approval_source' => 'preapproved_config' } }

        it 'is false' do
          expect(described_class.candidate?(audit_event)).to be(false)
        end
      end
    end

    context 'for a built-in tool that is not Delete-category' do
      let(:details) { { 'tool_name' => 'create_file_with_contents', 'approval_source' => 'preapproved_config' } }

      it 'is false, without loading the namespace catalog' do
        expect(Ai::ToolRules::GovernedMcpTools).not_to receive(:for)

        expect(described_class.candidate?(audit_event)).to be(false)
      end
    end

    context 'for an MCP tool, which needs the namespace catalog to classify' do
      let(:details) { { 'tool_name' => 'gitlab_get_merge_request', 'approval_source' => 'preapproved_config' } }

      it 'is true' do
        expect(described_class.candidate?(audit_event)).to be(true)
      end
    end

    context 'for a shell call the GitLab CLI synced, whose command GitLab classified when it ingested it' do
      where(:tool_name, :destructive_command, :candidate) do
        [
          ['Bash', true, true],
          ['Bash', false, false],
          ['run_command', false, false]
        ]
      end

      with_them do
        let(:details) do
          { 'tool_name' => tool_name, 'approval_source' => 'preapproved_config',
            'destructive_command' => destructive_command }
        end

        it 'follows the classification, whatever the tool name' do
          expect(described_class.candidate?(audit_event)).to be(candidate)
        end
      end

      context 'when a person approved the call' do
        let(:details) do
          { 'tool_name' => 'Bash', 'approval_source' => 'user_explicit', 'destructive_command' => true }
        end

        it 'is false' do
          expect(described_class.candidate?(audit_event)).to be(false)
        end
      end
    end

    it 'drops only built-in tools the detector would not count' do
      Ai::ToolRules::Registry.all_tool_names.each do |tool_name|
        event = AuditEvents::AiAuditEvent.new(audit_event.attributes.merge(
          'details' => { 'tool_name' => tool_name, 'approval_source' => 'preapproved_config' }
        ))
        next if described_class.candidate?(event)

        expect(described_class.new(project, control, event).send(:violation?)).to be(false), tool_name
      end
    end
  end

  describe '.details_keys' do
    it 'asks the scheduler for the keys the candidate checks read' do
      expect(described_class.details_keys)
        .to include('tool_name', 'approval_source', 'destructive_command')
    end
  end

  describe '#detect_violations' do
    where(:tool_name, :violation) do
      [
        ['run_command', true],
        ['run_git_command', true],
        ['gitlab_accept_merge_request', true],
        ['create_file_with_contents', false],
        ['read_file', false],
        ['an_unknown_tool', false]
      ]
    end

    with_them do
      let(:details) { { 'tool_name' => tool_name, 'approval_source' => 'preapproved_config' } }

      it 'creates a violation only for a Delete-category tool' do
        expect { detect_violations }
          .to change { ComplianceManagement::Projects::ComplianceViolation.count }.by(violation ? 1 : 0)
      end
    end

    it 'returns the violation linked to the event', :aggregate_failures do
      violation = detect_violations

      expect(violation).to be_persisted
      expect(violation).to have_attributes(
        audit_event_cloud_id: audit_event.cloud_event_id,
        audit_event_table_name: 'ai_audit_events',
        workflow_id: workflow.id,
        ai_governance_session_id: nil,
        compliance_control: control
      )
    end

    context 'when the call is in a session the GitLab CLI synced' do
      let_it_be(:session) do
        create(:ai_governance_session, :external, namespace: group, project: project, source: :claude_code_glab)
      end

      let(:workflow_id) { nil }
      let(:ai_governance_session_id) { session.id }
      let(:details) do
        { 'tool_name' => 'Bash', 'approval_source' => 'preapproved_config', 'destructive_command' => true }
      end

      it 'links the violation to the session', :aggregate_failures do
        violation = detect_violations

        expect(violation).to be_persisted
        expect(violation).to have_attributes(workflow_id: nil, ai_governance_session_id: session.id)
      end

      context 'when Claude Code allowed each command of the shell call without asking' do
        let(:details) do
          { 'tool_name' => 'Bash', 'approval_source' => 'preapproved_subcommands', 'destructive_command' => true }
        end

        it 'raises a violation' do
          expect(detect_violations).to be_persisted
        end
      end

      context 'when the event also carries the workflow, as while events are dual-written' do
        let(:workflow_id) { workflow.id }

        it 'links the violation to the workflow only', :aggregate_failures do
          violation = detect_violations

          expect(violation).to be_persisted
          expect(violation).to have_attributes(workflow_id: workflow.id, ai_governance_session_id: nil)
        end
      end

      context 'when it is a shell call whose command GitLab classified when it ingested it' do
        let(:details) do
          { 'tool_name' => 'Bash', 'approval_source' => 'preapproved_config', 'outcome' => 'pending',
            'destructive_command' => destructive_command }
        end

        context 'when the command deletes something' do
          let(:destructive_command) { true }

          it 'links a violation to the session, though the call has no outcome yet', :aggregate_failures do
            violation = detect_violations

            expect(violation).to be_persisted
            expect(violation).to have_attributes(workflow_id: nil, ai_governance_session_id: session.id)
          end
        end

        context 'when the command deletes nothing' do
          let(:destructive_command) { false }

          it 'does not create a violation' do
            expect(detect_violations).to be_nil
          end
        end
      end

      context 'when GitLab did not classify the call' do
        where(tool_name: %w[Read Bash run_command])

        with_them do
          let(:details) { { 'tool_name' => tool_name, 'approval_source' => 'preapproved_config' } }

          it 'does not create a violation' do
            expect(detect_violations).to be_nil
          end
        end
      end

      context 'when Claude Code called an MCP tool' do
        where(:tool_name, :violation) do
          [
            ['mcp__GitLab__accept_merge_request', true],
            ['mcp__gitlab__accept_merge_request', true],
            ['mcp__GitLab__delete_pipeline', true],
            ['mcp__GitLab__get_merge_request', false],
            ['mcp__GitLab__delete_issue', false],
            ['mcp__GitLab__run_command', false],
            ['mcp__GitLab__api_get', false],
            ['mcp__GitLab__save_merge_request', false],
            ['mcp__GitLab__gitlab_accept_merge_request', true],
            ['mcp__GitLab__gitlab_get_merge_request', false],
            ['mcp__GitLab__gitlab_api_get', false],
            ['mcp__GitLab__glab_accept_merge_request', false],
            ['mcp__jira__accept_merge_request', false],
            ['mcp__claude_ai_GitLab__accept_merge_request', true],
            ['mcp__claude_ai_Jira__accept_merge_request', false],
            ['mcp__GitLab__accept_merge_request__extra', false]
          ]
        end

        with_them do
          let(:details) { { 'tool_name' => tool_name, 'approval_source' => 'preapproved_config' } }

          it 'counts a tool of a server named GitLab as a Duo call to the same tool' do
            expect { detect_violations }
              .to change { ComplianceManagement::Projects::ComplianceViolation.count }.by(violation ? 1 : 0)
          end
        end

        # Duo's own tools of these names are not Delete-category either, so the table above cannot tell
        # a wrong rename apart.
        context 'when the server does not serve the tool, but Duo has a tool of that name' do
          where(tool_name: %w[mcp__GitLab__api_get mcp__GitLab__gitlab_api_get])

          with_them do
            let(:details) { { 'tool_name' => tool_name, 'approval_source' => 'preapproved_config' } }

            it 'classifies the call under its own name' do
              expect_next_instance_of(::Ai::Governance::ToolCallNames) do |names|
                expect(names).to receive(:resolve).with(tool_name).and_call_original
              end

              expect(detect_violations).to be_nil
            end
          end
        end

        context 'when the server serves a tool both with and without the documented prefix' do
          let(:details) { { 'tool_name' => 'mcp__GitLab__gitlab_tool', 'approval_source' => 'preapproved_config' } }

          it 'classifies the call as a Duo call to the tool of its own name' do
            allow(::Ai::ToolRules::GovernedMcpTools).to receive(:for)
              .and_return(instance_double(::Ai::ToolRules::GovernedMcpTools, names: %w[gitlab_tool tool]))
            expect_next_instance_of(::Ai::Governance::ToolCallNames) do |names|
              expect(names).to receive(:resolve).with('gitlab_gitlab_tool').and_return({ governed: false })
            end

            expect(detect_violations).to be_nil
          end
        end
      end
    end

    it 'returns the existing violation on a second run' do
      first = detect_violations

      expect(described_class.new(project, control, audit_event).detect_violations).to eq(first)
    end

    context 'when a person approved the call' do
      let(:details) { { 'tool_name' => 'run_command', 'approval_source' => 'user_explicit' } }

      it 'does not create a violation' do
        expect(detect_violations).to be_nil
      end
    end

    context 'when another job creates the violation between the lookup and the insert' do
      let!(:other_jobs_violation) do
        create(:project_compliance_violation, :ai_audit_event, project: project, namespace: project.namespace,
          compliance_control: control, audit_event_cloud_id: audit_event.cloud_event_id, workflow_id: workflow.id)
      end

      before do
        lookups = 0
        allow(ComplianceManagement::Projects::ComplianceViolation).to receive(:find_for_ai_audit_event)
          .and_wrap_original do |method, *args|
            lookups += 1
            lookups == 1 ? nil : method.call(*args)
          end
      end

      it 'returns the other job\'s violation' do
        expect { expect(detect_violations).to eq(other_jobs_violation) }
          .not_to change { ComplianceManagement::Projects::ComplianceViolation.count }
      end
    end
  end

  describe 'agreement with the delete_tools_require_approval control' do
    it 'classifies every governed tool as the control does' do
      mcp_tools = Ai::ToolRules::GovernedMcpTools.for(project.root_ancestor)
      control_delete_tools = ComplianceManagement::ComplianceRequirements::ProjectFields
        .send(:delete_category_tool_names, mcp_tools)
      tool_call_names = Ai::Governance::ToolCallNames.new(project)

      (Ai::ToolRules::Registry.all_tool_names + mcp_tools.rulable_names).each do |tool_name|
        resolved = tool_call_names.resolve(tool_name)
        detector_counts_it = resolved[:governed] && resolved[:action_type] == :destroy

        expect(detector_counts_it).to eq(control_delete_tools.include?(tool_name)), tool_name
      end
    end
  end
end
