# frozen_string_literal: true

require 'spec_helper'

RSpec.describe SystemNotes::EpicsService, feature_category: :portfolio_management do
  let_it_be(:group)   { create(:group) }
  let_it_be(:project) { create(:project, group: group) }
  let_it_be(:author)  { create(:user) }

  let(:noteable)      { create(:issue, project: project) }
  let(:issue)         { noteable }
  let(:epic)          { create(:epic, group: group) }

  describe '#change_epic_date_note' do
    let(:timestamp) { Time.current }

    context 'when start date was changed' do
      let(:noteable) { create(:epic) }

      subject(:system_note) do
        described_class.new(noteable: noteable, author: author).change_epic_date_note('start date', timestamp)
      end

      it_behaves_like 'a system note', exclude_project: true do
        let(:action) { 'epic_date_changed' }
      end

      it 'sets the note text' do
        expect(system_note.note).to eq "changed start date to #{timestamp.strftime('%b %-d, %Y')}"
      end
    end

    context 'when start date was removed' do
      let(:noteable) { create(:epic, start_date: timestamp) }

      subject(:system_note) do
        described_class.new(noteable: noteable, author: author).change_epic_date_note('start date', nil)
      end

      it_behaves_like 'a system note', exclude_project: true do
        let(:action) { 'epic_date_changed' }
      end

      it 'sets the note text' do
        expect(system_note.note).to eq 'removed the start date'
      end
    end

    context 'when the noteable is a project-level issue' do
      let(:noteable) { create(:issue, project: project) }

      subject(:system_note) do
        described_class.new(noteable: noteable, author: author).change_epic_date_note('start date', timestamp)
      end

      it_behaves_like 'a system note' do
        let(:action) { 'epic_date_changed' }
      end

      it 'persists the note keyed by the project', :aggregate_failures do
        expect(system_note).to be_persisted
        expect(system_note.project_id).to eq(project.id)
        expect(system_note.namespace_id).to be_nil
      end
    end

    context 'when the noteable is a group-level work item' do
      let(:noteable) { create(:work_item, :group_level, namespace: group) }

      subject(:system_note) do
        described_class.new(noteable: noteable, author: author).change_epic_date_note('start date', timestamp)
      end

      it_behaves_like 'a system note', exclude_project: true do
        let(:action) { 'epic_date_changed' }
      end

      it 'persists the note keyed by the namespace', :aggregate_failures do
        expect(system_note).to be_persisted
        expect(system_note.namespace_id).to eq(group.id)
        expect(system_note.project_id).to be_nil
      end
    end
  end

  describe '#issue_promoted' do
    context 'for note on the epic' do
      subject(:system_note) do
        described_class.new(noteable: epic, author: author).issue_promoted(issue, direction: :from)
      end

      it_behaves_like 'a system note', exclude_project: true do
        let(:action) { 'moved' }
        let(:expected_noteable) { epic }
      end

      it 'sets the note text' do
        expect(system_note.note).to eq("promoted from issue #{issue.to_reference(group)}")
      end
    end

    context 'for note on the epic when it is a work item' do
      let_it_be(:work_item) { create(:work_item, :issue, project: project) }

      subject(:system_note) do
        described_class.new(noteable: epic, author: author).issue_promoted(work_item, direction: :from)
      end

      it_behaves_like 'a system note', exclude_project: true do
        let(:action) { 'moved' }
        let(:expected_noteable) { epic }
      end

      it 'sets the note text' do
        expect(system_note.note).to eq("promoted from issue #{work_item.to_reference(group)}")
      end
    end

    context 'for note on the issue' do
      subject(:system_note) do
        described_class.new(noteable: issue, author: author).issue_promoted(epic, direction: :to)
      end

      it_behaves_like 'a system note' do
        let(:action) { 'moved' }
      end

      it 'sets the note text' do
        expect(system_note.note).to eq("promoted to epic #{epic.to_reference(project)}")
      end
    end
  end
end
