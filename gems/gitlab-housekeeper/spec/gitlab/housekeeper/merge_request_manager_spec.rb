# frozen_string_literal: true

require 'spec_helper'
require 'gitlab/housekeeper/merge_request_manager'

# rubocop:disable RSpec/MultipleMemoizedHelpers -- there are lots of parameters at play
RSpec.describe ::Gitlab::Housekeeper::MergeRequestManager do
  let(:git) { instance_double(::Gitlab::Housekeeper::Git) }
  let(:gitlab_client) { instance_double(::Gitlab::Housekeeper::GitlabClient) }
  let(:branch_name) { 'the-branch' }
  let(:keep) { instance_double(::Gitlab::Housekeeper::Keep) }
  let(:change) { create_change(identifiers: %w[the change]) }

  let(:manager) do
    described_class.new(
      git: git,
      target_branch: 'master',
      push_when_approved: false,
      push_when_conflict: true
    )
  end

  let(:project_scope) do
    {
      source_project_id: '123',
      source_branch: branch_name,
      target_branch: 'master',
      target_project_id: '456'
    }
  end

  before do
    stub_env('HOUSEKEEPER_FORK_PROJECT_ID', '123')
    stub_env('HOUSEKEEPER_TARGET_PROJECT_ID', '456')

    allow(::Gitlab::Housekeeper::GitlabClient).to receive(:new).and_return(gitlab_client)
  end

  describe 'project ids' do
    context 'when HOUSEKEEPER_FORK_PROJECT_ID env var is set' do
      it 'uses the fork project id as the source' do
        expect(gitlab_client).to receive(:closed_merge_request_exists?)
          .with(hash_including(source_project_id: '123'))
          .and_return(false)

        manager.closed_merge_request_exists?(branch_name)
      end
    end

    context 'when HOUSEKEEPER_FORK_PROJECT_ID env var is not set' do
      before do
        stub_env('HOUSEKEEPER_FORK_PROJECT_ID', nil)
      end

      it 'defaults the source to the target project id' do
        expect(gitlab_client).to receive(:closed_merge_request_exists?)
          .with(hash_including(source_project_id: '456'))
          .and_return(false)

        manager.closed_merge_request_exists?(branch_name)
      end
    end
  end

  describe '#closed_merge_request_exists?' do
    it 'delegates to the client with the project scope' do
      expect(gitlab_client).to receive(:closed_merge_request_exists?)
        .with(project_scope)
        .and_return(true)

      expect(manager.closed_merge_request_exists?(branch_name)).to be(true)
    end
  end

  describe '#existing_merge_request' do
    it 'delegates to the client with the project scope' do
      merge_request = { 'web_url' => 'https://example.com' }

      expect(gitlab_client).to receive(:get_existing_merge_request)
        .with(project_scope)
        .and_return(merge_request)

      expect(manager.existing_merge_request(branch_name)).to eq(merge_request)
    end
  end

  describe '#create_or_update' do
    before do
      allow(gitlab_client).to receive_messages(non_housekeeper_changes: [], get_existing_merge_request: nil,
        create_or_update_merge_request: { 'web_url' => 'https://example.com' })
      allow(git).to receive(:push)
    end

    it 'sets non_housekeeper_changes and creates the MR' do
      expect(gitlab_client).to receive(:non_housekeeper_changes)
        .with(project_scope)
        .and_return([:title])
      expect(gitlab_client).to receive(:create_or_update_merge_request)
        .with(change: change, **project_scope)
        .and_return({ 'web_url' => 'https://example.com' })
      allow(keep).to receive(:should_push_code?).and_return(false)

      manager.create_or_update(change, branch_name, keep)

      expect(change.non_housekeeper_changes).to eq([:title])
    end

    it 'pushes when the keep says to push code' do
      allow(keep).to receive(:should_push_code?)
        .with(change, false, push_when_conflict: true)
        .and_return(true)

      expect(git).to receive(:push).with(branch_name, change.push_options)

      manager.create_or_update(change, branch_name, keep)
    end

    it 'does not push when the keep says not to push code' do
      allow(keep).to receive(:should_push_code?).and_return(false)

      expect(git).not_to receive(:push)

      manager.create_or_update(change, branch_name, keep)

      expect(change.pushed).to be(false)
    end

    context 'when it pushes to an existing MR' do
      before do
        allow(manager).to receive(:sleep)
        allow(keep).to receive(:should_push_code?).and_return(true)
        allow(git).to receive(:head_sha).with(branch_name).and_return('new-sha')
        allow(gitlab_client).to receive(:merge_request_reviewers).and_return([])
      end

      it 'marks the change as pushed and waits until GitLab has the pushed commit' do
        allow(gitlab_client).to receive(:get_existing_merge_request)
          .and_return({ 'iid' => 1234, 'sha' => 'old-sha' }, { 'iid' => 1234, 'sha' => 'old-sha' },
            { 'iid' => 1234, 'sha' => 'new-sha' })

        manager.create_or_update(change, branch_name, keep)

        expect(change.pushed).to be(true)
        expect(manager).to have_received(:sleep).with(2).once
        expect(gitlab_client).to have_received(:get_existing_merge_request).exactly(3).times
      end

      it 'gives up after the last attempt' do
        allow(gitlab_client).to receive(:get_existing_merge_request).and_return({ 'iid' => 1234, 'sha' => 'old-sha' })

        manager.create_or_update(change, branch_name, keep)

        expect(gitlab_client).to have_received(:get_existing_merge_request)
          .exactly(described_class::PUSH_ATTEMPTS + 1).times
      end
    end

    context 'when the MR exists and has approved reviewers' do
      let(:person) { { 'id' => 1, 'username' => 'person' } }
      let(:other_person) { { 'id' => 2, 'username' => 'other-person' } }
      let(:bot) { { 'id' => 3, 'username' => 'bot' } }
      let(:reviewers_scope) { { target_project_id: '456', iid: 1234 } }

      def reviewers(person_state, other_person_state = 'unreviewed', bot_state = 'approved')
        [
          { 'user' => person, 'state' => person_state },
          { 'user' => other_person, 'state' => other_person_state },
          { 'user' => bot, 'state' => bot_state }
        ]
      end

      before do
        allow(manager).to receive(:sleep)
        allow(keep).to receive(:should_push_code?).and_return(true)
        allow(git).to receive(:head_sha).with(branch_name).and_return('the-sha')
        allow(gitlab_client).to receive(:get_existing_merge_request).and_return({ 'iid' => 1234, 'sha' => 'the-sha' })
        allow(gitlab_client).to receive(:bot?) { |user| user['username'] == 'bot' }
        allow(gitlab_client).to receive(:request_review)
      end

      it 'requests a new review from the people whose approval the push reset, once GitLab resets it' do
        allow(gitlab_client).to receive(:merge_request_reviewers).with(**reviewers_scope)
          .and_return(reviewers('approved'), reviewers('approved'), reviewers('unapproved', 'unapproved', 'unapproved'))

        manager.create_or_update(change, branch_name, keep)

        expect(git).to have_received(:push).ordered
        expect(gitlab_client).to have_received(:create_or_update_merge_request).ordered
        expect(gitlab_client).to have_received(:request_review)
          .with(**reviewers_scope, usernames: %w[person]).ordered
        expect(manager).to have_received(:sleep).once
        expect(change.approvals_reset).to be(true)
      end

      it 'stops waiting once GitLab resets some approvals and keeps others' do
        allow(gitlab_client).to receive(:merge_request_reviewers)
          .and_return(reviewers('approved', 'approved'), reviewers('unapproved', 'approved'))

        manager.create_or_update(change, branch_name, keep)

        expect(manager).not_to have_received(:sleep)
        expect(gitlab_client).to have_received(:request_review).with(**reviewers_scope, usernames: %w[person])
      end

      it 'logs a failed request and still returns the MR' do
        allow(gitlab_client).to receive(:merge_request_reviewers)
          .and_return(reviewers('approved'), reviewers('unapproved'))
        allow(gitlab_client).to receive(:request_review).and_raise(::Gitlab::Housekeeper::GitlabClient::Error, 'boom')

        result = nil
        expect { result = manager.create_or_update(change, branch_name, keep) }
          .to output(/Requesting a new review failed: boom/).to_stdout

        expect(result).to eq({ 'web_url' => 'https://example.com' })
      end

      it 'asks no one when the push keeps the approvals' do
        allow(gitlab_client).to receive(:merge_request_reviewers).and_return(reviewers('approved'))

        manager.create_or_update(change, branch_name, keep)

        expect(gitlab_client).to have_received(:merge_request_reviewers)
          .exactly(described_class::APPROVAL_RESET_ATTEMPTS + 1).times
        expect(gitlab_client).not_to have_received(:request_review)
        expect(change.approvals_reset).to be(false)
      end

      it 'does not wait or ask anyone when no person approved' do
        allow(gitlab_client).to receive(:merge_request_reviewers).and_return(reviewers('unapproved'))

        manager.create_or_update(change, branch_name, keep)

        expect(gitlab_client).to have_received(:merge_request_reviewers).once
        expect(gitlab_client).not_to have_received(:request_review)
      end

      it 'logs a failure to read the reviewers before the push and still pushes and returns the MR' do
        allow(gitlab_client).to receive(:merge_request_reviewers)
          .and_raise(::Gitlab::Housekeeper::GitlabClient::Error, 'boom')

        result = nil
        expect { result = manager.create_or_update(change, branch_name, keep) }
          .to output(/Reading the reviewers failed: boom/).to_stdout

        expect(git).to have_received(:push)
        expect(gitlab_client).not_to have_received(:request_review)
        expect(result).to eq({ 'web_url' => 'https://example.com' })
      end

      it 'leaves the reviewers alone when it does not push' do
        allow(keep).to receive(:should_push_code?).and_return(false)
        allow(gitlab_client).to receive(:merge_request_reviewers)

        manager.create_or_update(change, branch_name, keep)

        expect(gitlab_client).not_to have_received(:merge_request_reviewers)
        expect(gitlab_client).not_to have_received(:request_review)
      end
    end
  end

  describe '#setup' do
    context 'when an existing merge request is found' do
      it 'sets mr attributes without creating' do
        allow(gitlab_client).to receive(:get_existing_merge_request)
          .and_return({ 'web_url' => 'https://example.com', 'has_conflicts' => true })

        expect(gitlab_client).not_to receive(:create_or_update_merge_request)

        manager.setup(change, branch_name, keep)

        expect(change.mr_web_url).to eq('https://example.com')
        expect(change.has_conflicts).to be(true)
      end
    end

    context 'when GitLab is still checking the merge status' do
      before do
        allow(manager).to receive(:sleep)
      end

      it 'waits for the check before reading conflicts' do
        allow(gitlab_client).to receive(:get_existing_merge_request).and_return(
          { 'web_url' => 'https://example.com', 'merge_status' => 'checking', 'has_conflicts' => false },
          { 'web_url' => 'https://example.com', 'merge_status' => 'cannot_be_merged', 'has_conflicts' => true }
        )

        manager.setup(change, branch_name, keep)

        expect(change.has_conflicts).to be(true)
        expect(gitlab_client).to have_received(:get_existing_merge_request).twice
      end

      it 'gives up after the last attempt' do
        allow(gitlab_client).to receive(:get_existing_merge_request)
          .and_return({ 'web_url' => 'https://example.com', 'merge_status' => 'unchecked' })

        manager.setup(change, branch_name, keep)

        expect(gitlab_client).to have_received(:get_existing_merge_request)
          .exactly(described_class::MERGE_STATUS_ATTEMPTS).times
      end
    end

    context 'when no existing merge request is found' do
      it 'creates the merge request and sets its attributes' do
        allow(keep).to receive(:should_push_code?).and_return(false)
        allow(gitlab_client).to receive_messages(get_existing_merge_request: nil, non_housekeeper_changes: [],
          create_or_update_merge_request: { 'web_url' => 'https://created.example.com' })

        manager.setup(change, branch_name, keep)

        expect(change.mr_web_url).to eq('https://created.example.com')
        expect(change.has_conflicts).to be(false)
      end
    end
  end
end
# rubocop:enable RSpec/MultipleMemoizedHelpers
