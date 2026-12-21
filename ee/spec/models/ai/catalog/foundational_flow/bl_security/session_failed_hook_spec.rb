# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ai::Catalog::FoundationalFlow::BlSecurity::SessionFailedHook, :clean_gitlab_redis_shared_state,
  :request_store, feature_category: :duo_agent_platform do
  let_it_be(:group) { create(:group) }
  let_it_be(:project) { create(:project, :repository, group: group) }
  let_it_be(:user) { create(:user, developer_of: project) }
  let_it_be(:merge_request) { create(:merge_request, source_project: project) }

  let(:pipeline) { create(:ci_pipeline, project: project, ref: 'workload-branch') }
  let!(:build) { create(:ci_build, :running, pipeline: pipeline) }
  let(:workflow_attributes) { {} }
  let(:workflow) do
    create(
      :duo_workflows_workflow, :failed, project: project, user: user, goal: merge_request.iid.to_s,
      workflow_definition: Ai::Catalog::FoundationalFlow::BL_SECURITY_FLOW_REFERENCE, **workflow_attributes
    )
  end

  let(:expected_note) do
    s_('FoundationalFlow|The business logic scan did not complete. ' \
      'Run a new pipeline to scan this merge request again.')
  end

  let(:notes) { merge_request.notes.where(note: expected_note) }

  subject(:call) { described_class.call(workflow: workflow) }

  before do
    create(:duo_workflows_workload, workflow: workflow, workload: create(:ci_workload, pipeline: pipeline))
  end

  context 'when the flag is on' do
    it 'fails the running scan job with the no_updates_running reason', :aggregate_failures do
      call

      expect(build.reload).to be_failed
      expect(build.failure_reason).to eq('no_updates_running')
    end

    it 'posts one internal note on the merge request', :aggregate_failures do
      call

      expect(notes.count).to eq(1)
      expect(notes.first).to be_internal
      expect(notes.first.author).to eq(user)
    end

    it 'posts no second note when called again' do
      call

      expect { described_class.call(workflow: workflow) }.not_to change { merge_request.notes.count }
    end

    context 'when the session has a merge request of its own' do
      let(:other_merge_request) { create(:merge_request, source_project: project, source_branch: 'fix') }
      let(:workflow_attributes) { { merge_request: other_merge_request } }

      it 'notes that merge request', :aggregate_failures do
        call

        expect(other_merge_request.notes.where(note: expected_note).count).to eq(1)
        expect(notes).to be_empty
      end
    end

    context 'when the session has a service account' do
      let(:service_account) { create(:composite_identity_service_account_for_project, project: project) }
      let(:workflow_attributes) { { service_account: service_account } }

      it 'authors an internal note as the service account', :aggregate_failures do
        call

        expect(notes.count).to eq(1)
        expect(notes.first).to be_internal
        expect(notes.first.author).to eq(service_account)
      end
    end

    context 'when the author may not mark the note internal' do
      let_it_be(:project) { create(:project, :public, :repository) }
      let(:user) { create(:user) }
      let(:merge_request) { create(:merge_request, source_project: project) }

      it 'posts no note' do
        expect { call }.not_to change { merge_request.notes.count }
      end
    end

    context 'when saving the note fails' do
      let(:unsaved_note) do
        Note.new.tap { |n| n.errors.add(:base, 'cannot save') }
      end

      before do
        allow_next_instance_of(Notes::CreateService) do |service|
          allow(service).to receive(:execute).and_return(unsaved_note)
        end
      end

      it 'raises and releases the lease so a retry posts the note', :aggregate_failures do
        expect { call }.to raise_error(
          described_class::NoteNotSavedError, "workflow #{workflow.id}, merge request #{merge_request.id}: cannot save"
        )

        allow_next_instance_of(Notes::CreateService) do |service|
          allow(service).to receive(:execute).and_call_original
        end

        expect { described_class.call(workflow: workflow) }.to change { notes.count }.by(1)
      end
    end

    context 'when posting the note raises' do
      before do
        allow_next_instance_of(Notes::CreateService) do |service|
          allow(service).to receive(:execute).and_raise(StandardError, 'boom')
        end
      end

      it 'releases the lease so a retry posts the note', :aggregate_failures do
        expect { call }.to raise_error(StandardError, 'boom')

        allow_next_instance_of(Notes::CreateService) do |service|
          allow(service).to receive(:execute).and_call_original
        end

        expect { described_class.call(workflow: workflow) }.to change { notes.count }.by(1)
      end
    end

    context 'when the session is no longer failed' do
      before do
        workflow.update_column(
          :status, Ai::DuoWorkflows::Workflow.state_machines[:status].states[:running].value
        )
      end

      it 'does nothing', :aggregate_failures do
        expect { call }.not_to change { merge_request.notes.count }
        expect(build.reload).to be_running
      end
    end

    context 'when the scan job already completed' do
      let!(:build) { create(:ci_build, :success, pipeline: pipeline) }

      it 'leaves the job alone and still posts the note', :aggregate_failures do
        call

        expect(build.reload).to be_success
        expect(notes.count).to eq(1)
      end
    end

    context 'when the scan job is still pending' do
      let!(:build) { create(:ci_build, :pending, pipeline: pipeline) }

      it 'fails the job with the no_updates_running reason', :aggregate_failures do
        call

        expect(build.reload).to be_failed
        expect(build.failure_reason).to eq('no_updates_running')
      end
    end

    context 'when the merge request is merged' do
      let(:merge_request) { create(:merge_request, :merged, source_project: project, source_branch: 'fix') }

      it 'still drops the job and posts no note', :aggregate_failures do
        call

        expect(build.reload).to be_failed
        expect(notes).to be_empty
      end
    end

    context 'when the session has no workload' do
      before do
        Ai::DuoWorkflows::WorkflowsWorkload.where(workflow_id: workflow.id).delete_all
      end

      it 'drops no job and still posts the note', :aggregate_failures do
        call

        expect(build.reload).to be_running
        expect(notes.count).to eq(1)
      end
    end

    context 'when no merge request is found' do
      let(:workflow_attributes) { { goal: '0' } }

      it 'still drops the job and posts no note', :aggregate_failures do
        expect { call }.not_to raise_error

        expect(build.reload).to be_failed
        expect(Note.where(note: expected_note)).to be_empty
      end
    end
  end

  context 'when the flag is off' do
    before do
      stub_feature_flags(bl_security_session_failed_hook: false)
    end

    it 'changes nothing', :aggregate_failures do
      expect { call }.not_to change { merge_request.notes.count }
      expect(build.reload).to be_running
    end
  end
end
