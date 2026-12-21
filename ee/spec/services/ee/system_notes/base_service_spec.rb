# frozen_string_literal: true

require 'spec_helper'

RSpec.describe SystemNotes::BaseService, feature_category: :agent_observability do
  using RSpec::Parameterized::TableSyntax

  let_it_be(:group) { create(:group) }
  let_it_be(:project) { create(:project, group: group) }
  let_it_be(:user) { create(:user, developer_of: project) }
  let_it_be(:other_user) { create(:user, developer_of: project) }
  let_it_be_with_refind(:issue) { create(:issue, project: project) }

  let(:workflow) { create(:duo_workflows_workflow, project: project, user: user) }
  let(:author) { user }
  let(:service) { SystemNotes::IssuablesService.new(noteable: issue, container: project, author: author) }

  let(:session_links) { Ai::DuoWorkflows::WorkflowNote.where(workflow: workflow) }

  subject(:system_note) { service.change_description }

  around do |example|
    ::Gitlab::ApplicationContext.with_context(duo_workflow_id: workflow.id.to_s) { example.run }
  end

  before do
    allow(::Gitlab::Llm::StageCheck).to receive(:available?).with(project, :duo_workflow).and_return(true)
    stub_ee_application_setting(duo_features_enabled: true)
    allow_next_instance_of(::Ai::UserAuthorizer) do |authorizer|
      allow(authorizer).to receive(:allowed_to_use?).with(:duo_agent_platform, anything).and_return(true)
    end
  end

  shared_examples 'links the note to the session' do
    it 'records one session_event link', :aggregate_failures do
      expect { system_note }.to change { session_links.count }.by(1)

      expect(system_note).to be_persisted
      expect(session_links.last).to have_attributes(note_id: system_note.id, link_type: 'session_event')
    end
  end

  shared_examples 'does not link the note' do
    it 'creates the note without a link', :aggregate_failures do
      expect { system_note }.not_to change { Ai::DuoWorkflows::WorkflowNote.count }

      expect(system_note).to be_persisted
    end
  end

  it_behaves_like 'links the note to the session'

  it 'keeps the person as the author' do
    expect(system_note.author).to eq(user)
  end

  it 'refreshes open pages through the note subscription' do
    expect(GraphqlTriggers).to receive(:work_item_note_updated).with(anything, an_instance_of(Note))

    system_note
  end

  context 'with other note types the session can cause' do
    where(:method_name, :args) do
      :change_title                 | ['old title']
      :discussion_lock              | []
      :change_issue_confidentiality | []
    end

    with_them do
      subject(:system_note) { service.public_send(method_name, *args) }

      it_behaves_like 'links the note to the session'
    end

    context 'with an assignee change' do
      subject(:system_note) { service.change_issuable_assignees([other_user]) }

      it_behaves_like 'links the note to the session'
    end

    context 'with a related item' do
      subject(:system_note) { service.relate_issuable(create(:issue, project: project)) }

      it_behaves_like 'links the note to the session'
    end
  end

  context 'with a group-level work item' do
    let_it_be(:epic) { create(:work_item, :epic, namespace: group) }

    let(:service) { SystemNotes::IssuablesService.new(noteable: epic, container: group, author: author) }

    before do
      allow(::Gitlab::Llm::StageCheck).to receive(:available?).with(group, :duo_workflow).and_return(true)
    end

    it_behaves_like 'links the note to the session'
  end

  context 'when one service creates several notes' do
    it 'resolves the session once' do
      expect(::Ai::FlowTriggers::CallerContext).to receive(:request_session_for).once
        .and_call_original

      service.change_description
      service.change_title('old title')
    end
  end

  context 'when no Duo workflow id is in the request context' do
    around do |example|
      ::Gitlab::ApplicationContext.with_context(duo_workflow_id: nil) { example.run }
    end

    it_behaves_like 'does not link the note'

    it 'does not look up any workflow' do
      expect(::Ai::DuoWorkflows::Workflow).not_to receive(:find_by_id)

      system_note
    end
  end

  context 'when the author may not update the workflow' do
    let(:author) { other_user }

    it_behaves_like 'does not link the note'
  end

  context 'when the session runs as a service account' do
    let_it_be(:service_account) { create(:user, :ai_service_account, developer_of: project) }

    let(:workflow) do
      create(:duo_workflows_workflow, project: project, user: user, service_account: service_account)
    end

    context 'when the person who started the session sends the header with their own token' do
      it_behaves_like 'does not link the note'
    end

    context 'when the request is authenticated as the service account acting for the person', :request_store do
      before do
        stub_licensed_features(ai_workflows: true)
        ::Gitlab::Auth::Identity.link_from_scoped_user(service_account, user, context: :authentication)
      end

      it_behaves_like 'links the note to the session'

      it 'stores the person who started the session as the author' do
        expect(system_note.author).to eq(user)
      end

      context 'when agent_presence_note_author is disabled' do
        before do
          stub_feature_flags(agent_presence_note_author: false)
        end

        it_behaves_like 'does not link the note'

        it 'stores the service account as the author' do
          expect(system_note.author).to eq(service_account)
        end
      end
    end

    context 'when the service account acts for another person', :request_store do
      let(:author) { other_user }

      before do
        stub_licensed_features(ai_workflows: true)
        ::Gitlab::Auth::Identity.link_from_scoped_user(service_account, other_user, context: :authentication)
      end

      it_behaves_like 'does not link the note'
    end
  end

  context 'when resolving the session raises' do
    before do
      allow(::Ai::DuoWorkflows::Workflow).to receive(:find_by_id).and_raise(StandardError)
    end

    it 'tracks the error and keeps the note', :aggregate_failures do
      expect(::Gitlab::ErrorTracking).to receive(:track_exception)
        .with(an_instance_of(StandardError), workflow_id: workflow.id.to_s)

      expect { system_note }.not_to change { Ai::DuoWorkflows::WorkflowNote.count }
      expect(system_note).to be_persisted
    end
  end

  context 'when linking raises' do
    before do
      allow_next_instance_of(::Ai::DuoWorkflows::LinkArtifactService) do |link_service|
        allow(link_service).to receive(:execute).and_raise(StandardError)
      end
    end

    it 'tracks the error and keeps the note', :aggregate_failures do
      expect(::Gitlab::ErrorTracking).to receive(:track_exception)
        .with(an_instance_of(StandardError), workflow_id: workflow.id)

      expect(system_note).to be_persisted
    end
  end

  context 'when the surrounding transaction rolls back' do
    it 'writes no link' do
      expect do
        Note.transaction do
          service.change_description
          raise ActiveRecord::Rollback
        end
      end.not_to change { Ai::DuoWorkflows::WorkflowNote.count }
    end
  end

  context 'when the surrounding transaction commits' do
    it 'writes the link after the commit' do
      note = nil

      Note.transaction do
        note = service.change_description
        expect(Ai::DuoWorkflows::WorkflowNote.where(note_id: note.id)).not_to exist
      end

      expect(session_links.where(note_id: note.id).pluck(:link_type)).to eq(['session_event'])
    end
  end

  context 'when the note is a session lifecycle note' do
    let(:service) { SystemNotes::AgentsService.new(noteable: issue, container: project, author: author) }

    subject(:system_note) { service.agent_session_started(workflow, user, user) }

    it 'links the note once without resolving the request session' do
      expect(::Ai::FlowTriggers::CallerContext).not_to receive(:request_session_for)

      expect { system_note }.to change { session_links.count }.by(1)
    end
  end

  context 'when the note is not persisted' do
    before do
      allow(Note).to receive(:create).and_return(Note.new)
      allow(service).to receive(:track_unpersisted_note)
    end

    it 'does not link' do
      expect(::Ai::DuoWorkflows::LinkArtifactService).not_to receive(:new)

      expect { system_note }.not_to change { Ai::DuoWorkflows::WorkflowNote.count }
    end
  end
end
