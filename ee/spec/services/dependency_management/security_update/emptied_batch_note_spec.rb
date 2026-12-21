# frozen_string_literal: true

require 'spec_helper'

RSpec.describe DependencyManagement::SecurityUpdate::EmptiedBatchNote, feature_category: :dependency_management do
  let_it_be(:project) { create(:project) }
  let_it_be(:author) { create(:user, :service_account, developer_of: project) }
  let_it_be(:merge_request) { create(:merge_request, source_project: project) }

  describe '.post' do
    def post
      described_class.post(merge_request: merge_request, author: author)
    end

    it 'posts the note as the author, and tracks nothing', :aggregate_failures do
      expect(Gitlab::ErrorTracking).not_to receive(:track_exception)

      post

      expect(merge_request.notes.user).to contain_exactly(have_attributes(
        author: author,
        note: s_('DependencyManagement|GitLab closed this merge request because this lockfile has no vulnerabilities ' \
          'left for auto-remediation to fix. GitLab fixes a vulnerability that is not dismissed or resolved, has a ' \
          'fix available, and is at or above the severity threshold. If GitLab finds one, it opens a new merge ' \
          'request. To keep this merge request, reopen it.')
      ))
    end

    it 'tracks a note the service could not save, once' do
      unsaved = build(:note, noteable: merge_request, project: project, author: author)
      unsaved.errors.add(:base, 'Maximum number of comments exceeded')
      allow_next_instance_of(::Notes::CreateService) do |service|
        allow(service).to receive(:execute).and_return(unsaved)
      end

      expect(Gitlab::ErrorTracking).to receive(:track_exception).once
        .with(an_instance_of(ActiveRecord::RecordInvalid), merge_request_id: merge_request.id)

      post
    end

    it 'tracks a failure instead of raising' do
      allow(::Notes::CreateService).to receive(:new).and_raise(StandardError, 'boom')

      expect(Gitlab::ErrorTracking).to receive(:track_exception)
        .with(an_instance_of(StandardError), merge_request_id: merge_request.id)
      expect { post }.not_to raise_error
    end
  end
end
