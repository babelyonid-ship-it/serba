# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ai::FlowTriggers::AuditDispatchService, feature_category: :dap_triggers do
  let_it_be(:project) { create(:project) }
  let_it_be(:user) { create(:user, developer_of: project) }
  let_it_be(:service_account) { create(:user, :service_account) }
  let_it_be(:flow_trigger) { create(:ai_flow_trigger, project: project) }

  let(:branch_payload) do
    {
      ref: 'refs/workloads/abcdef12345',
      sha: 'c1a2b3c4',
      source_branch: 'main',
      requested_source_branch: 'feature',
      fell_back_to_default_branch: true
    }
  end

  let(:workflow) do
    create(:duo_workflows_workflow,
      project: project,
      user: user,
      service_account: service_account,
      trigger_flow_trigger_id: flow_trigger.id,
      trigger_event_type: :merge_request,
      trigger_source: :human)
  end

  subject(:execute) do
    described_class.new(workflow: workflow, project: project, branch_payload: branch_payload).execute
  end

  describe '#execute' do
    it 'records a project-scoped audit event on the workflow with the resolved code' do
      expect(::Gitlab::Audit::Auditor).to receive(:audit).with(
        hash_including(
          name: 'flow_trigger_dispatched',
          author: user,
          scope: project,
          target: workflow,
          message: 'Dispatched a Duo flow run from a trigger',
          additional_details: hash_including(
            ref: 'refs/workloads/abcdef12345',
            sha: 'c1a2b3c4',
            source_branch: 'main',
            requested_source_branch: 'feature',
            fell_back_to_default_branch: true
          )
        )
      )

      execute
    end

    it 'persists the event against the project' do
      expect { execute }.to change {
        AuditEvents::ProjectAuditEvent.where(project_id: project.id, event_name: 'flow_trigger_dispatched').count
      }.by(1)
    end

    it 'records a negative fallback verdict' do
      branch_payload[:fell_back_to_default_branch] = false

      expect(::Gitlab::Audit::Auditor).to receive(:audit).with(
        hash_including(
          additional_details: hash_including(fell_back_to_default_branch: false)
        )
      )

      execute
    end

    context 'when the run did not come from a trigger' do
      let(:workflow) { create(:duo_workflows_workflow, project: project, user: user) }

      it 'records nothing' do
        expect(::Gitlab::Audit::Auditor).not_to receive(:audit)

        execute
      end
    end

    context 'when auditing raises' do
      let(:audit_error) { StandardError.new('Audit service unavailable') }

      before do
        allow(::Gitlab::Audit::Auditor).to receive(:audit).and_raise(audit_error)
      end

      it 'tracks the exception and does not raise' do
        expect(Gitlab::ErrorTracking).to receive(:track_exception).with(
          audit_error, hash_including(workflow_id: workflow.id)
        )

        expect { execute }.not_to raise_error
      end
    end
  end
end
