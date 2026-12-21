# frozen_string_literal: true

require 'spec_helper'

RSpec.describe NotesFinder, feature_category: :portfolio_management do
  let(:group) { create(:group) }
  let(:user) { create(:group_member, :owner, group: group, user: create(:user)).user }
  let(:epic) { create(:epic, :opened, author: user, group: group) }
  let!(:note) { create(:note_on_epic, noteable: epic) }

  before do
    stub_licensed_features(epics: true)
  end

  describe '#target' do
    subject(:target) do
      described_class.new(user, { target_id: epic.id, target_type: 'epic', group_id: group.id }).target
    end

    it 'returns an epic' do
      expect(target).to eq(epic)
    end

    it 'fails if group id is missing' do
      expect { described_class.new(user, { target_id: epic.id, target_type: 'epic' }).target }.to raise_error(ArgumentError)
    end
  end

  describe '#execute' do
    context 'when using target id and type of epics' do
      subject(:notes) do
        described_class.new(user, { target_id: epic.id, target_type: 'epic', group_id: group.id }).execute
      end

      it 'returns the expected notes' do
        expect(notes).to eq([note])
      end

      it 'fails if group id is missing' do
        expect { described_class.new(user, { target_id: epic.id, target_type: 'epic' }).execute }.to raise_error(ArgumentError)
      end
    end

    context 'when using an explicit epic target' do
      subject(:notes) { described_class.new(user, { target: epic }).execute }

      it 'returns the expected notes' do
        expect(notes).to eq([note])
      end
    end

    context 'when notes on public epic in a public group' do
      let_it_be_with_reload(:epic) { create(:epic) }
      let_it_be(:public_group) { epic.group }
      let_it_be(:guest_member) { create(:user) }
      let_it_be(:reporter_member) { create(:user) }
      let_it_be(:guest_group_member) { create(:group_member, :guest, user: guest_member, source: public_group) }
      let_it_be(:reporter_group_member) { create(:group_member, :reporter, user: reporter_member, source: public_group) }
      let_it_be_with_reload(:internal_note) { create(:note_on_epic, noteable: epic, internal: true) }
      let(:public_note) { note }

      it 'shows all notes when the current_user has reporter access' do
        notes = described_class.new(reporter_member, target: epic).execute
        expect(notes).to contain_exactly internal_note, public_note
      end

      it 'shows only public notes when the current_user has guest access' do
        notes = described_class.new(guest_member, target: epic).execute
        expect(notes).to contain_exactly public_note
      end
    end

    context 'with a workplan session token', :request_store do
      let_it_be(:project) { create(:project) }
      let_it_be(:developer) { create(:user, developer_of: project) }
      let_it_be(:issue) { create(:issue, project: project) }
      let_it_be(:public_note) { create(:note, project: project, noteable: issue) }
      let_it_be(:internal_note) { create(:note, project: project, noteable: issue, confidential: true) }
      let_it_be(:workplan_workflow) do
        create(:duo_workflows_workflow, project: project, user: developer,
          workflow_definition: ::Ai::Catalog::FoundationalFlow.workplan_v1.reference)
      end

      subject(:notes) { described_class.new(developer, project: project, target: issue).execute }

      it 'excludes internal notes' do
        ::Current.token_info = { token_scopes: [:ai_workflows, :"duo_workflow:#{workplan_workflow.id}"] }

        expect(notes).to contain_exactly(public_note)
      end

      it 'keeps internal notes for a token not bound to a session' do
        ::Current.token_info = { token_scopes: [:ai_workflows] }

        expect(notes).to contain_exactly(public_note, internal_note)
      end
    end
  end
end
