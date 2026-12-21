# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Mcp::Audit::CaptureToolCallService, feature_category: :mcp_server do
  let_it_be(:current_user) { create(:user, :with_namespace) }
  let_it_be(:outsider) { create(:user, :with_namespace) }
  let_it_be(:group) { create(:group, developers: current_user) }
  let_it_be(:project) { create(:project, group: group) }

  let(:user) { current_user }
  let(:scope) { { project: project } }
  let(:kinds) { [:tool_invoked] }
  let(:arguments) { { 'param' => 'value' } }
  let(:details) { {} }
  let(:session) { create(:ai_governance_session, :mcp, user: current_user, namespace: group) }
  let(:capture_event_service) { instance_double(::Mcp::Audit::CaptureEventService, job_attributes: {}) }

  subject(:execute) do
    described_class.new(
      current_user: user, scope: scope, kinds: kinds, tool_name: 'test_tool', arguments: arguments, **details
    ).execute
  end

  before do
    allow(::Mcp::Audit::CaptureEventService).to receive(:new).and_return(capture_event_service)
    allow(::Mcp::Audit::ResolveSessionService).to receive(:new)
      .and_return(instance_double(::Mcp::Audit::ResolveSessionService, execute: session))
    allow(::Ai::DuoWorkflows::ProcessAuditEventsWorker).to receive(:perform_async)
    allow(::AuditEvents::AiAuditEvents::Settings).to receive(:storage_enabled?).and_return(true)
    allow(::Ai::Governance::AgentGovernance).to receive(:enabled_for?).and_return(true)
  end

  def session_container
    execute

    container = nil
    expect(::Mcp::Audit::ResolveSessionService).to have_received(:new) { |**kwargs| container = kwargs[:container] }
    container
  end

  it 'queues the event for the session' do
    execute

    expect(::Mcp::Audit::CaptureEventService).to have_received(:new)
      .with(hash_including(current_user: current_user, session: session, kind: :tool_invoked, tool_name: 'test_tool'))
    expect(::Ai::DuoWorkflows::ProcessAuditEventsWorker).to have_received(:perform_async).with([{}]).once
  end

  context 'with the details of a failed call' do
    let(:kinds) { %i[tool_invoked tool_failed] }
    let(:error) { StandardError.new('boom') }
    let(:details) do
      { error: error, duration_s: 0.5, dispatched_tool_name: 'update_merge_request', failure_reason: 'error' }
    end

    it 'passes them to every event', :aggregate_failures do
      execute

      kinds.each do |kind|
        expect(::Mcp::Audit::CaptureEventService).to have_received(:new).with(hash_including(kind: kind, **details))
      end
    end

    it 'queues both events in one job' do
      execute

      expect(::Ai::DuoWorkflows::ProcessAuditEventsWorker).to have_received(:perform_async).with([{}, {}]).once
    end
  end

  context 'when the arguments carry a secret' do
    let(:arguments) { { 'project_id' => 'g/p', 'private_token' => 'glpat-secret' } }

    it 'redacts it and keeps the rest' do
      execute

      expect(::Mcp::Audit::CaptureEventService).to have_received(:new)
        .with(hash_including(arguments: { 'project_id' => 'g/p', 'private_token' => '[FILTERED]' }))
    end
  end

  context 'when neither storage nor streaming is enabled for the container' do
    before do
      allow(::AuditEvents::AiAuditEvents::Settings).to receive(:stored_or_streamed?).and_return(false)
    end

    it 'builds no events and queues no job', :aggregate_failures do
      execute

      expect(::AuditEvents::AiAuditEvents::Settings).to have_received(:stored_or_streamed?)
        .with(project, source: :mcp)
      expect(::Mcp::Audit::CaptureEventService).not_to have_received(:new)
      expect(::Ai::DuoWorkflows::ProcessAuditEventsWorker).not_to have_received(:perform_async)
    end

    it 'creates no session, so session_started is not queued' do
      execute

      expect(::Mcp::Audit::ResolveSessionService).not_to have_received(:new)
    end

    context 'when the ai_governance_session_gate feature flag is disabled' do
      before do
        stub_feature_flags(ai_governance_session_gate: false)
      end

      it 'still creates the session, but queues no job', :aggregate_failures do
        execute

        expect(::Mcp::Audit::ResolveSessionService).to have_received(:new)
        expect(::Ai::DuoWorkflows::ProcessAuditEventsWorker).not_to have_received(:perform_async)
      end
    end
  end

  context 'when only streaming is enabled' do
    before do
      allow(::AuditEvents::AiAuditEvents::Settings)
        .to receive_messages(storage_enabled?: false, streaming_enabled?: true)
    end

    it 'queues the event' do
      execute

      expect(::Ai::DuoWorkflows::ProcessAuditEventsWorker).to have_received(:perform_async)
    end
  end

  context 'when no session can be resolved' do
    let(:session) { nil }

    it 'queues nothing' do
      execute

      expect(::Ai::DuoWorkflows::ProcessAuditEventsWorker).not_to have_received(:perform_async)
    end
  end

  context 'when the mcp_session_audit_events feature flag is disabled' do
    let(:scope) { {} }

    before do
      stub_feature_flags(mcp_session_audit_events: false)
    end

    it 'captures nothing' do
      execute

      expect(::Mcp::Audit::CaptureEventService).not_to have_received(:new)
    end

    it 'skips the default namespace lookup' do
      expect(current_user).not_to receive(:user_preference)

      execute
    end
  end

  context 'when the mcp_session_audit_events feature flag is enabled for one group only' do
    let_it_be(:other_group) { create(:group, developers: current_user) }

    before do
      stub_feature_flags(mcp_session_audit_events: group)
    end

    it 'captures a call into a project of that group' do
      execute

      expect(::Mcp::Audit::CaptureEventService).to have_received(:new)
    end

    context 'with a call into another group' do
      let(:scope) { { namespace: other_group } }

      it 'captures nothing' do
        execute

        expect(::Mcp::Audit::CaptureEventService).not_to have_received(:new)
      end
    end

    context 'with a call that falls back to the user namespace' do
      let(:scope) { {} }

      it 'captures nothing' do
        execute

        expect(::Mcp::Audit::CaptureEventService).not_to have_received(:new)
      end
    end

    context 'with a call into that group from a non-member, which is audited in their own namespace' do
      let(:user) { outsider }

      it 'captures nothing' do
        execute

        expect(::Mcp::Audit::CaptureEventService).not_to have_received(:new)
      end
    end
  end

  describe 'session container authorization' do
    context 'when the user is a member of the project' do
      it 'scopes the session to the project' do
        expect(session_container).to eq(project)
      end
    end

    context 'when the user is a member of the group' do
      let(:scope) { { namespace: group } }

      it 'scopes the session to the group' do
        expect(session_container).to eq(group)
      end
    end

    context 'when the user is not a member of the private project' do
      let(:user) { outsider }
      let_it_be(:private_project) { create(:project, :private) }
      let(:scope) { { project: private_project } }

      it 'falls back to the user namespace' do
        expect(session_container).to eq(outsider.namespace)
      end
    end

    context 'when the user can read the project but is not a member' do
      let(:user) { outsider }
      let_it_be(:public_project) { create(:project, :public) }
      let(:scope) { { project: public_project } }

      it 'falls back to the user namespace' do
        expect(session_container).to eq(outsider.namespace)
      end
    end

    context 'when the user can read the group but is not a member' do
      let(:user) { outsider }
      let_it_be(:public_group) { create(:group, :public) }
      let(:scope) { { namespace: public_group } }

      it 'falls back to the user namespace' do
        expect(session_container).to eq(outsider.namespace)
      end
    end

    context 'when an instance admin is not a member of the project' do
      let_it_be(:admin) { create(:admin) }
      let_it_be(:public_project) { create(:project, :public) }
      let(:user) { admin }
      let(:scope) { { project: public_project } }

      before do
        allow(admin).to receive(:can_admin_all_resources?).and_return(true)
      end

      it 'keeps the session scoped to the project' do
        expect(session_container).to eq(public_project)
      end
    end

    context 'when an organization owner is not a member of the project' do
      let_it_be(:private_project) { create(:project, :private) }
      let_it_be(:organization_owner) { create(:organization_owner, organization: private_project.organization).user }
      let(:user) { organization_owner }
      let(:scope) { { project: private_project } }

      it 'keeps the session scoped to the project' do
        expect(session_container).to eq(private_project)
      end
    end

    context 'when the call names nothing and the user has a Duo default namespace' do
      let_it_be(:default_namespace) { create(:group) }
      let(:scope) { {} }

      before do
        allow(current_user.user_preference).to receive(:duo_default_namespace_with_fallback)
          .and_return(default_namespace)
      end

      it 'prefers it over the personal namespace' do
        expect(session_container).to eq(default_namespace)
      end
    end
  end

  describe 'the AI Governance gate' do
    let_it_be_with_reload(:gated_project) { create(:project, group: group) }
    let(:scope) { { project: gated_project } }

    before do
      allow(::Ai::Governance::AgentGovernance).to receive(:enabled_for?).and_call_original
    end

    context 'when AI Governance is off for the container' do
      it 'creates no session and queues nothing', :aggregate_failures do
        execute

        expect(::Mcp::Audit::ResolveSessionService).not_to have_received(:new)
        expect(::Mcp::Audit::CaptureEventService).not_to have_received(:new)
        expect(::Ai::DuoWorkflows::ProcessAuditEventsWorker).not_to have_received(:perform_async)
      end
    end

    context 'when AI Governance is on for the container' do
      before do
        gated_project.project_setting.update!(ai_governance_enabled: true)
      end

      it 'queues the event' do
        execute

        expect(::Ai::DuoWorkflows::ProcessAuditEventsWorker).to have_received(:perform_async)
      end
    end

    context 'when the container is a personal namespace on GitLab.com' do
      let_it_be_with_reload(:personal_user) { create(:user, :with_namespace) }
      let(:user) { personal_user }
      let(:scope) { {} }

      before do
        stub_saas_features(gitlab_com_subscriptions: true)
        personal_user.namespace.namespace_settings.update!(ai_governance_enabled: true)
      end

      it 'creates no session and queues nothing', :aggregate_failures do
        execute

        expect(::Mcp::Audit::ResolveSessionService).not_to have_received(:new)
        expect(::Mcp::Audit::CaptureEventService).not_to have_received(:new)
      end
    end
  end
end
