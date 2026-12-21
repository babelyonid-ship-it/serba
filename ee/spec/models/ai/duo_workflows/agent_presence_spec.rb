# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ai::DuoWorkflows::AgentPresence, feature_category: :duo_agent_platform do
  let_it_be(:root) { create(:group) }
  let_it_be(:human) { build_stubbed(:user) }
  let_it_be(:service_account) { build_stubbed(:service_account) }

  describe '.session_user_as_author?' do
    context 'when agent_presence_note_author is enabled for the root namespace' do
      before do
        stub_feature_flags(agent_presence_note_author: root)
      end

      it 'is true' do
        expect(described_class.session_user_as_author?(root)).to be(true)
      end
    end

    context 'when agent_presence_note_author is enabled for another root namespace only' do
      before do
        stub_feature_flags(agent_presence_note_author: create(:group))
      end

      it 'is false' do
        expect(described_class.session_user_as_author?(root)).to be(false)
      end
    end
  end

  describe '.output_author' do
    subject(:output_author) do
      described_class.output_author(
        posting_user, service_account_id: service_account.id, session_user: human, root: root
      )
    end

    let(:posting_user) { service_account }

    it 'returns the session user for what the service account posts' do
      expect(output_author).to eq(human)
    end

    context 'when another user posts' do
      let(:posting_user) { build_stubbed(:user) }

      it 'keeps the poster' do
        expect(output_author).to eq(posting_user)
      end
    end

    context 'when agent_presence_note_author is disabled' do
      before do
        stub_feature_flags(agent_presence_note_author: false)
      end

      it 'keeps the service account' do
        expect(output_author).to eq(service_account)
      end
    end
  end

  context 'with a session that created records' do
    let_it_be(:project) { create(:project) }
    let_it_be(:session_human) { create(:user, developer_of: project) }
    let_it_be(:session_service_account) { create(:user, :ai_service_account, developer_of: project) }
    let_it_be(:workflow) do
      create(:duo_workflows_workflow, project: project, user: session_human, service_account: session_service_account)
    end

    let_it_be(:issue) { create(:issue, project: project) }
    let_it_be(:merge_request) { create(:merge_request, source_project: project) }

    before_all do
      ::Ai::DuoWorkflows::WorkflowWorkItem.ensure_link(
        workflow: workflow, artifact: WorkItem.find(issue.id), link_type: :created)
      ::Ai::DuoWorkflows::WorkflowMergeRequest.ensure_link(
        workflow: workflow, artifact: merge_request, link_type: :created)
    end

    describe '.created_session' do
      it 'returns the session that created an issue or merge request', :aggregate_failures do
        expect(described_class.created_session(issue)).to eq(workflow)
        expect(described_class.created_session(merge_request)).to eq(workflow)
      end

      it 'returns nil for a record no session created', :aggregate_failures do
        expect(described_class.created_session(create(:issue, project: project))).to be_nil
        expect(described_class.created_session(create(:note, project: project))).to be_nil
      end
    end

    describe '.created_record_note_author', :request_store do
      subject(:note_author) { described_class.created_record_note_author(record, user) }

      let(:record) { issue }
      let(:user) { session_human }

      before do
        ::Gitlab::Auth::Identity.link_from_scoped_user(session_service_account, session_human, context: :authentication)
      end

      it 'returns the session human for the human with the composite identity linked' do
        expect(note_author).to eq(session_human)
      end

      context 'when the user is the session service account' do
        let(:user) { session_service_account }

        it 'returns the session human' do
          expect(note_author).to eq(session_human)
        end
      end

      context 'when the record is a merge request' do
        let(:record) { merge_request }

        it 'returns the session human' do
          expect(note_author).to eq(session_human)
        end
      end

      context 'when agent_presence_note_author is disabled' do
        before do
          stub_feature_flags(agent_presence_note_author: false)
        end

        it 'returns the service account' do
          expect(note_author).to eq(session_service_account)
        end
      end

      context 'when no session created the record' do
        let(:record) { create(:issue, project: project) }

        it { is_expected.to be_nil }
      end

      context 'when the user is not acting through a service account' do
        let(:user) { create(:user, developer_of: project) }

        it { is_expected.to be_nil }
      end

      context 'when there is no user' do
        let(:user) { nil }

        it { is_expected.to be_nil }
      end

      context 'when the user is a service account other than the session one' do
        let_it_be(:other_service_account) { create(:user, :ai_service_account, developer_of: project) }
        let(:user) { other_service_account }

        it { is_expected.to be_nil }
      end
    end
  end
end
