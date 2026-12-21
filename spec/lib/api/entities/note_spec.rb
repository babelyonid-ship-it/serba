# frozen_string_literal: true

require 'spec_helper'

RSpec.describe API::Entities::Note, feature_category: :team_planning do
  let_it_be(:user) { create(:user) }
  let_it_be(:project) { create(:project, :repository) }

  subject(:entity) { described_class.new(note, current_user: user).as_json }

  describe 'noteable_iid' do
    context 'when the note is on an issue, work item, or merge request' do
      where(:factory) do
        %i[note_on_issue note_on_work_item note_on_merge_request]
      end

      with_them do
        let(:note) { create(factory, project: project) }

        it 'returns the iid of the noteable' do
          expect(entity[:noteable_iid]).to eq(note.noteable.iid)
        end
      end
    end

    context 'when the note is on another object' do
      # The description names these as examples of notes with a null `noteable_iid`.
      where(:factory) do
        %i[note_on_project_snippet note_on_commit note_on_design note_on_wiki_page]
      end

      with_them do
        let(:note) { create(factory, project: project) }

        it 'returns nil' do
          expect(entity).to include(noteable_iid: nil)
        end
      end
    end
  end

  describe 'commit_id' do
    context 'when a diff note on a merge request was added while viewing a single commit' do
      let(:merge_request) { create(:merge_request, source_project: project) }
      let(:note) do
        create(:diff_note_on_merge_request, project: project, noteable: merge_request,
          commit_id: merge_request.diff_head_sha)
      end

      it 'returns the SHA of that commit' do
        expect(entity[:commit_id]).to eq(merge_request.diff_head_sha)
      end
    end

    context 'when a diff note on a merge request was added on the full diff' do
      let(:note) { create(:diff_note_on_merge_request, project: project, commit_id: nil) }

      it 'returns the key with a nil value' do
        expect(entity).to include(commit_id: nil)
      end
    end

    context 'when the note is not a diff note on a merge request' do
      where(:factory) do
        %i[note_on_merge_request diff_note_on_commit]
      end

      with_them do
        let(:note) { create(factory, project: project) }

        it 'does not return the key' do
          expect(entity).not_to have_key(:commit_id)
        end
      end
    end
  end
end
