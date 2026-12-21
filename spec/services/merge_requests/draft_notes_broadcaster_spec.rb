# frozen_string_literal: true

require 'spec_helper'

RSpec.describe MergeRequests::DraftNotesBroadcaster, feature_category: :code_review_workflow do
  let_it_be(:merge_request) { create(:merge_request) }
  let_it_be(:user) { create(:user) }

  subject(:broadcaster) { described_class.new(merge_request) }

  describe '#enabled?' do
    it { is_expected.to be_enabled }

    context 'when live_draft_notes_updates is disabled' do
      before do
        stub_feature_flags(live_draft_notes_updates: false)
      end

      it { is_expected.not_to be_enabled }
    end
  end

  describe '#broadcast' do
    it "broadcasts the change only to the user's stream for the merge request" do
      expect(Noteable::NotesChannel).to receive(:broadcast_to).once.with(
        [merge_request, user], event: 'drafts_updated', action: 'created', draft_ids: [1]
      )

      broadcaster.broadcast(user, action: 'created', draft_ids: 1)
    end

    it 'does not broadcast when no drafts changed' do
      expect(Noteable::NotesChannel).not_to receive(:broadcast_to)

      broadcaster.broadcast(user, action: 'deleted', draft_ids: [])
    end

    context 'when live_draft_notes_updates is disabled' do
      before do
        stub_feature_flags(live_draft_notes_updates: false)
      end

      it 'does not broadcast' do
        expect(Noteable::NotesChannel).not_to receive(:broadcast_to)

        broadcaster.broadcast(user, action: 'created', draft_ids: [1])
      end
    end
  end
end
