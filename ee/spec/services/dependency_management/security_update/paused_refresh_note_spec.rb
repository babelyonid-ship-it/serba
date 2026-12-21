# frozen_string_literal: true

require 'spec_helper'

RSpec.describe DependencyManagement::SecurityUpdate::PausedRefreshNote, feature_category: :dependency_management do
  let_it_be(:project) { create(:project, :repository) }
  let_it_be(:author) { create(:user, :service_account, developer_of: project) }
  let_it_be(:person) { create(:user, developer_of: project) }
  let_it_be_with_reload(:merge_request) { create(:merge_request, source_project: project) }

  let(:reason) { :human_owned }

  def post_once
    described_class.post_once(merge_request: merge_request, author: author, reason: reason)
  end

  def paused_notes
    merge_request.notes.authored_by(author)
      .select { |note| note.note.include?('dependency_management_refresh_paused') }
  end

  shared_context 'with commits pushed to the source branch' do
    let!(:original_head) { project.repository.commit(merge_request.source_branch).sha }

    after do
      head = project.repository.commit(merge_request.source_branch).sha
      unless head == original_head
        project.repository.update_branch(merge_request.source_branch, user: author, newrev: original_head,
          oldrev: head)
      end
    end

    # @note A fresh record, because a loaded merge request memoizes its source branch head.
    def push_and_record_version(user)
      project.repository.create_file(user, "#{user.username}.md", 'x', message: 'edit',
        branch_name: merge_request.source_branch)
      MergeRequest.find(merge_request.id).reload_diff(user)
    end
  end

  describe '.post_once' do
    it 'explains why updates stopped and names merge and revert as the ways out', :aggregate_failures do
      expect { post_once }.to change { merge_request.notes.authored_by(author).count }.by(1)

      body = paused_notes.first.note
      expect(body).to include(s_(
        'DependencyManagement|GitLab stopped updating this merge request because it can no longer ' \
          'confirm that the branch holds only its own changes. To let GitLab update it again, merge it, ' \
          'or revert the commits GitLab did not write.'
      ))
      # A person's close records a dismissal, so closing is never offered as a way out.
      expect(body).not_to match(/clos/i)
    end

    context 'when GitLab cannot check the branch history' do
      let(:reason) { :history_unchecked }

      it 'says GitLab tries again, and names merge or a new target as the ways out', :aggregate_failures do
        post_once

        body = paused_notes.first.note
        expect(body).to include(s_(
          'DependencyManagement|GitLab stopped updating this merge request because it cannot check the ' \
            'branch history. GitLab tries again on its next run. If the branch has too many commits or no ' \
            'shared history with the target branch, merge it to end the pause. If the target branch no ' \
            'longer exists, change the target branch.'
        ))
        expect(body).not_to match(/revert|clos/i)
      end
    end

    it 'posts the note only once' do
      2.times { post_once }

      expect(paused_notes.size).to eq(1)
    end

    it 'does not count a comment by someone else' do
      create(:note, noteable: merge_request, project: project, note: "#{described_class.marker(reason)}\n\nx")

      expect { post_once }.to change { paused_notes.size }.from(0).to(1)
    end

    it 'does not count another comment by the service account' do
      create(:note, noteable: merge_request, project: project, author: author, note: 'unrelated')

      expect { post_once }.to change { paused_notes.size }.from(0).to(1)
    end

    context 'when the branch gets new commits after the note' do
      include_context 'with commits pushed to the source branch'

      it 'posts again for a hold that follows a refresh by the service account' do
        post_once
        travel_to(1.minute.from_now) { push_and_record_version(author) }

        travel_to(2.minutes.from_now) do
          expect { post_once }.to change { paused_notes.size }.from(1).to(2)
        end
      end

      it 'does not post again after a push by a person during the hold' do
        push_and_record_version(author)
        travel_to(1.minute.from_now) { post_once }
        travel_to(2.minutes.from_now) { push_and_record_version(person) }

        travel_to(3.minutes.from_now) do
          expect { post_once }.not_to change { paused_notes.size }
        end
      end

      it 'posts once more when the reason changes during the hold', :aggregate_failures do
        described_class.post_once(merge_request: merge_request, author: author, reason: :history_unchecked)
        travel_to(1.minute.from_now) { push_and_record_version(person) }

        travel_to(2.minutes.from_now) do
          expect { 2.times { post_once } }.to change { paused_notes.size }.from(1).to(2)
        end
        expect(paused_notes.last.note).to start_with(described_class.marker(:human_owned))
      end
    end

    it 'tracks a reason that is not a hold, and posts nothing', :aggregate_failures do
      expect(Gitlab::ErrorTracking).to receive(:track_exception)
        .with(an_instance_of(KeyError), merge_request_id: merge_request.id)

      expect { described_class.post_once(merge_request: merge_request, author: author, reason: :unknown) }
        .not_to change { merge_request.notes.count }
    end

    it 'tracks a failure instead of raising' do
      allow(::Notes::CreateService).to receive(:new).and_raise(StandardError, 'boom')

      expect(Gitlab::ErrorTracking).to receive(:track_exception)
        .with(an_instance_of(StandardError), merge_request_id: merge_request.id)
      expect { post_once }.not_to raise_error
    end

    it 'tracks a note the service could not save' do
      unsaved = build(:note, noteable: merge_request, project: project, author: author)
      unsaved.errors.add(:base, 'Maximum number of comments exceeded')
      allow_next_instance_of(::Notes::CreateService) do |service|
        allow(service).to receive(:execute).and_return(unsaved)
      end

      expect(Gitlab::ErrorTracking).to receive(:track_exception)
        .with(an_instance_of(ActiveRecord::RecordInvalid), merge_request_id: merge_request.id)

      post_once
    end
  end

  describe '.note_waiting_finding' do
    def note_waiting_finding
      described_class.note_waiting_finding(merge_request: merge_request, author: author, reason: reason)
    end

    let(:waiting_message) do
      s_('DependencyManagement|GitLab is waiting to fix new vulnerabilities in this lockfile that this merge ' \
        'request does not cover. GitLab tries to fix them here after it can update this merge request again, ' \
        'or in a new merge request after this one is merged.')
    end

    it 'adds the waiting sentence after the hold message and keeps the marker first' do
      post_once
      hold_body = paused_notes.first.note

      note_waiting_finding

      expect(paused_notes.first.note).to eq("#{hold_body}\n\n#{waiting_message}\n\n#{described_class::WAITING_MARKER}")
    end

    it 'keeps the hold message as it was posted' do
      hold_body = "#{described_class.marker(:human_owned)}\n\nAn older explanation."
      create(:note, noteable: merge_request, project: project, author: author, note: hold_body)

      note_waiting_finding

      expect(paused_notes.first.note).to eq("#{hold_body}\n\n#{waiting_message}\n\n#{described_class::WAITING_MARKER}")
    end

    it 'edits the hold note only once' do
      post_once
      note_waiting_finding

      expect(::Notes::UpdateService).not_to receive(:new)

      note_waiting_finding
    end

    it 'does not look up the last version when the note already has the sentence' do
      post_once
      note_waiting_finding

      expect(DependencyManagement::SecurityUpdate::BranchOwnership).not_to receive(:last_bot_version_created_at)

      note_waiting_finding
    end

    it 'posts no second note' do
      post_once

      expect { 2.times { note_waiting_finding } }.not_to change { merge_request.notes.count }
    end

    it 'does nothing without a hold note', :aggregate_failures do
      expect(::Notes::UpdateService).not_to receive(:new)

      expect { note_waiting_finding }.not_to change { merge_request.notes.count }
    end

    it 'keeps post_once from posting again after the edit' do
      post_once
      note_waiting_finding

      expect { post_once }.not_to change { merge_request.notes.count }
    end

    context 'when the hold note is from an earlier hold' do
      include_context 'with commits pushed to the source branch'

      it 'leaves it alone' do
        post_once
        travel_to(1.minute.from_now) { push_and_record_version(author) }

        travel_to(2.minutes.from_now) do
          expect { note_waiting_finding }.not_to change { paused_notes.first.note }
        end
      end

      it 'leaves it alone when it already has the sentence' do
        post_once
        note_waiting_finding
        travel_to(1.minute.from_now) { push_and_record_version(author) }

        travel_to(2.minutes.from_now) do
          expect(::Notes::UpdateService).not_to receive(:new)

          note_waiting_finding
        end
      end
    end

    context 'when GitLab cannot check the branch history' do
      let(:reason) { :history_unchecked }

      it 'edits the history_unchecked note and keeps its marker first' do
        post_once

        note_waiting_finding

        expect(paused_notes.first.note).to start_with(described_class.marker(:history_unchecked))
          .and end_with("\n\n#{described_class::WAITING_MARKER}")
      end
    end

    it 'edits only the note of the given reason', :aggregate_failures do
      %i[human_owned history_unchecked].each do |hold_reason|
        described_class.post_once(merge_request: merge_request, author: author, reason: hold_reason)
      end

      described_class.note_waiting_finding(merge_request: merge_request, author: author, reason: :history_unchecked)

      notes = paused_notes.index_by { |note| note.note[/paused:(\w+)/, 1] }
      expect(notes['history_unchecked'].note).to end_with(described_class::WAITING_MARKER)
      expect(notes['human_owned'].note).not_to include(described_class::WAITING_MARKER)
    end

    it 'tracks a failed edit instead of raising' do
      post_once
      allow(::Notes::UpdateService).to receive(:new).and_raise(StandardError, 'boom')

      expect(Gitlab::ErrorTracking).to receive(:track_exception)
        .with(an_instance_of(StandardError), merge_request_id: merge_request.id)
      expect { note_waiting_finding }.not_to raise_error
    end

    it 'tracks an edit the service could not save' do
      post_once
      unsaved = build(:note, noteable: merge_request, project: project, author: author)
      unsaved.errors.add(:base, 'Note is too long')
      allow_next_instance_of(::Notes::UpdateService) do |service|
        allow(service).to receive(:execute).and_return(unsaved)
      end

      expect(Gitlab::ErrorTracking).to receive(:track_exception)
        .with(an_instance_of(ActiveRecord::RecordInvalid), merge_request_id: merge_request.id)

      note_waiting_finding
    end
  end
end
