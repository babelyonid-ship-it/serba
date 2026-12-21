# frozen_string_literal: true

require 'spec_helper'

RSpec.describe DraftNotes::DestroyService, feature_category: :code_review_workflow do
  let(:merge_request) { create(:merge_request) }
  let(:project) { merge_request.target_project }
  let(:user) { merge_request.author }

  def destroy(draft_note = nil)
    DraftNotes::DestroyService.new(merge_request, user).execute(draft_note)
  end

  it 'destroys a single draft note' do
    drafts = create_list(:draft_note, 2, merge_request: merge_request, author: user)

    expect { destroy(drafts.first) }
      .to change { DraftNote.count }.by(-1)

    expect(DraftNote.count).to eq(1)
  end

  it "notifies the author's open pages" do
    draft = create(:draft_note, merge_request: merge_request, author: user)

    allow(Noteable::NotesChannel).to receive(:broadcast_to)
    expect(Noteable::NotesChannel).to receive(:broadcast_to).with(
      [merge_request, user], event: 'drafts_updated', action: 'deleted', draft_ids: [draft.id]
    )

    destroy(draft)
  end

  it "notifies the author's open pages of every deleted draft" do
    drafts = create_list(:draft_note, 2, merge_request: merge_request, author: user)

    allow(Noteable::NotesChannel).to receive(:broadcast_to)
    expect(Noteable::NotesChannel).to receive(:broadcast_to).with(
      [merge_request, user], event: 'drafts_updated', action: 'deleted', draft_ids: match_array(drafts.map(&:id))
    )

    destroy # rubocop:disable Rails/SaveBang -- destroy is this spec's helper that runs the service, not ActiveRecord#destroy
  end

  it 'destroys all draft notes for a user in a merge request' do
    create_list(:draft_note, 2, merge_request: merge_request, author: user)

    expect { destroy }.to change { DraftNote.count }.by(-2) # rubocop:disable Rails/SaveBang
    expect(DraftNote.count).to eq(0)
  end

  it 'updates reviewer state when all draft notes are deleted' do
    draft = create(:draft_note, merge_request: merge_request, author: user)

    expect_next_instance_of(
      MergeRequests::UpdateReviewerStateService,
      project: project, current_user: user
    ) do |service|
      expect(service).to receive(:execute).with(merge_request, 'unreviewed')
    end

    destroy(draft)
  end

  context 'diff highlight cache clearing' do
    context 'when destroying one draft note' do
      it 'clears highlighting cache if unfold required' do
        drafts = create_list(:draft_note, 2, merge_request: merge_request, author: user)

        allow(drafts.first).to receive_message_chain(:diff_file, :unfolded?).and_return(true)
        expect(merge_request).to receive_message_chain(:diffs, :clear_cache)

        destroy(drafts.first)
      end
    end

    context 'when destroying all draft notes of a user' do
      it 'clears highlighting cache if unfold required for any' do
        create_list(:draft_note, 2, merge_request: merge_request, author: user)

        allow_next_found_instance_of(DraftNote) do |draft|
          allow(draft).to receive_message_chain(:diff_file, :unfolded?).and_return(true)
        end
        expect(merge_request).to receive_message_chain(:diffs, :clear_cache)

        destroy # rubocop:disable Rails/SaveBang
      end
    end
  end
end
