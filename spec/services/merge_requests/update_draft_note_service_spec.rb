# frozen_string_literal: true

require 'spec_helper'

RSpec.describe MergeRequests::UpdateDraftNoteService, feature_category: :code_review_workflow do
  let_it_be(:merge_request) { create(:merge_request) }
  let_it_be(:user) { merge_request.author }

  let(:draft_note) { create(:draft_note, merge_request: merge_request, author: user, note: 'Before') }
  let(:params) { { note: 'After' } }

  subject(:result) { described_class.new(merge_request, user, params).execute(draft_note) }

  it 'updates the draft note' do
    expect(result).to be_success
    expect(result.payload[:draft_note]).to eq(draft_note)
    expect(draft_note.reload.note).to eq('After')
  end

  it "notifies the author's open pages" do
    expect(Noteable::NotesChannel).to receive(:broadcast_to).with(
      [merge_request, user], event: 'drafts_updated', action: 'updated', draft_ids: [draft_note.id]
    )

    result
  end

  context 'when the draft note fails to save' do
    before do
      allow(draft_note).to receive(:save).and_return(false)
      draft_note.errors.add(:base, 'Error 1')
    end

    it 'returns an error without notifying' do
      expect(Noteable::NotesChannel).not_to receive(:broadcast_to)

      expect(result).to be_error
      expect(result.message).to eq('Error 1')
      expect(draft_note.reload.note).to eq('Before')
    end
  end
end
