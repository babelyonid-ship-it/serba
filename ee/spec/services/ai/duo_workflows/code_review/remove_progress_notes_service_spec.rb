# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ai::DuoWorkflows::CodeReview::RemoveProgressNotesService, feature_category: :dap_code_review do
  let_it_be(:project) { create(:project) }
  let_it_be(:merge_request) { create(:merge_request, source_project: project, target_project: project) }

  let(:review_bot) { build_stubbed(:user, user_type: :duo_code_review_bot) }

  let!(:progress_notes) do
    Array.new(2) do
      ::SystemNotes::MergeRequestsService.new(
        noteable: merge_request,
        container: project,
        author: review_bot
      ).duo_code_review_started
    end
  end

  let!(:other_note) { create(:note, noteable: merge_request, project: project) }

  let!(:other_merge_request_progress_note) do
    other_merge_request = create(:merge_request, source_project: project, target_project: project,
      source_branch: 'other-branch')

    ::SystemNotes::MergeRequestsService.new(
      noteable: other_merge_request,
      container: project,
      author: review_bot
    ).duo_code_review_started
  end

  subject(:execute) { described_class.new(merge_request: merge_request).execute }

  it 'removes every progress note and keeps other notes', :aggregate_failures do
    execute

    expect(Note.where(id: progress_notes.map(&:id))).to be_empty
    expect(Note.exists?(other_note.id)).to be(true)
    expect(Note.exists?(other_merge_request_progress_note.id)).to be(true)
  end

  context 'when a code review is in flight' do
    before do
      create(:duo_workflows_workflow, :running, project: project, merge_request_id: merge_request.id,
        workflow_definition: ::Ai::Catalog::FoundationalFlow.code_review_v1.foundational_flow_reference)
    end

    it 'keeps the progress notes' do
      expect { execute }.not_to change { Note.where(id: progress_notes.map(&:id)).count }
    end
  end
end
