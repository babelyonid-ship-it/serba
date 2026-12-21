# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Groups::TransferService, :sidekiq_inline, feature_category: :groups_and_projects do
  let_it_be_with_reload(:user) { create(:user) }

  let(:transfer_service) { described_class.new(group, user) }

  context 'when transferring labels' do
    let(:new_parent_group) { create(:group, :private, owners: user) }
    let(:parent_group) { create(:group, owners: user) }
    let(:group) { create(:group, parent: parent_group) }
    let(:project) { create(:project, group: group) }

    it 'delegates transfer to Labels::TransferService' do
      expect_next_instance_of(Labels::TransferService, user, project.group, project) do |labels_transfer_service|
        expect(labels_transfer_service).to receive(:execute).once.and_call_original
      end

      transfer_service.execute(new_parent_group)
    end
  end

  context 'when transferring milestones #security' do
    let(:new_parent_group) { create(:group, :private, owners: user) }
    let(:parent_group) { create(:group, :private, owners: user) }
    let(:group) { create(:group, :private, parent: parent_group) }
    let(:subgroup) { create(:group, :private, parent: group) }
    let(:project) { create(:project, :private, group: subgroup) }
    let(:parent_milestone) { create(:milestone, group: parent_group, title: 'Parent milestone') }
    let(:group_milestone) { create(:milestone, group: group, title: 'Group milestone') }
    let!(:issue) { create(:issue, project: project, milestone: parent_milestone) }
    let!(:merge_request) { create(:merge_request, source_project: project, milestone: parent_milestone) }
    let!(:issue_with_group_milestone) { create(:issue, project: project, milestone: group_milestone) }

    shared_examples 'moves issues and merge requests off the old parent milestone' do
      it 'replaces the old parent milestone with a project milestone' do
        transfer_service.execute(target_group)

        new_milestone = issue.reload.milestone

        expect(new_milestone).to have_attributes(project: project, group: nil, title: parent_milestone.title)
        expect(merge_request.reload.milestone).to eq(new_milestone)
      end

      it 'keeps milestones of the transferred group' do
        transfer_service.execute(target_group)

        expect(issue_with_group_milestone.reload.milestone).to eq(group_milestone)
      end
    end

    context 'when transferring to another parent group' do
      let(:target_group) { new_parent_group }

      it_behaves_like 'moves issues and merge requests off the old parent milestone'
    end

    context 'when transferring to the top level' do
      let(:target_group) { nil }

      it_behaves_like 'moves issues and merge requests off the old parent milestone'
    end

    context 'when the old parent milestone is still in the new hierarchy' do
      let(:parent_group) { create(:group, :private, parent: new_parent_group) }
      let(:parent_milestone) { create(:milestone, group: new_parent_group) }

      it 'keeps the milestone' do
        transfer_service.execute(new_parent_group)

        expect(issue.reload.milestone).to eq(parent_milestone)
        expect(merge_request.reload.milestone).to eq(parent_milestone)
      end
    end

    context 'when the project is archived' do
      let(:project) { create(:project, :private, :archived, group: subgroup) }

      it 'clears the old parent milestone' do
        transfer_service.execute(new_parent_group)

        expect(issue.reload.milestone).to be_nil
        expect(merge_request.reload.milestone).to be_nil
      end

      it 'still lets the issue and merge request be updated after unarchiving' do
        transfer_service.execute(new_parent_group)
        project.update!(archived: false)

        expect(issue.reload.update(title: 'New title')).to be(true)
        expect(merge_request.reload.update(title: 'New title')).to be(true)
      end
    end

    context 'when moving milestones fails for one project' do
      let(:other_project) { create(:project, :private, group: subgroup) }
      let!(:other_issue) { create(:issue, project: other_project, milestone: parent_milestone) }
      let(:error) { StandardError.new('statement timeout') }
      let(:failing_service) { instance_double(Milestones::TransferService) }

      before do
        allow(failing_service).to receive(:execute).and_raise(error)
        allow(Milestones::TransferService).to receive(:new).and_call_original
        allow(Milestones::TransferService).to receive(:new)
          .with(user, parent_group, project).and_return(failing_service)
      end

      it 'tracks the error, moves the other projects and finishes the transfer' do
        expect(Gitlab::ErrorTracking).to receive(:track_exception)
          .with(error, project_id: project.id, group_id: group.id)
        expect(transfer_service).to receive(:post_update_hooks).and_call_original

        expect(transfer_service.execute(new_parent_group)).to be(true)

        expect(group.reload.parent).to eq(new_parent_group)
        expect(issue.reload.milestone).to eq(parent_milestone)
        expect(other_issue.reload.milestone).to have_attributes(project: other_project, title: parent_milestone.title)
      end
    end

    context 'when the group is a root group' do
      let(:group) { create(:group, :private, owners: user) }
      let!(:issue) { create(:issue, project: project, milestone: group_milestone) }
      let!(:merge_request) { create(:merge_request, source_project: project, milestone: group_milestone) }

      it 'does not call Milestones::TransferService' do
        expect(Milestones::TransferService).not_to receive(:new)

        transfer_service.execute(new_parent_group)
      end
    end
  end

  context 'when disabling merge request collaboration on access reduction' do
    let(:group) { create(:group, :public, owners: user) }
    let!(:project) { create(:project, :public, group: group) }

    context 'when the new parent group is private' do
      let_it_be(:new_parent_group, freeze: false) { create(:group, :private, owners: user) }

      it 'enqueues the worker for the affected projects' do
        expect(::MergeRequests::DisableCollaborationOnUnauthorizedWorker)
          .to receive(:bulk_perform_async).with([[project.id]])

        transfer_service.execute(new_parent_group)
      end

      context 'when no project visibility is reduced' do
        let(:group) { create(:group, :private, owners: user) }
        let!(:project) { create(:project, :private, group: group) }

        it 'does not enqueue the worker' do
          expect(::MergeRequests::DisableCollaborationOnUnauthorizedWorker)
            .not_to receive(:bulk_perform_async)

          transfer_service.execute(new_parent_group)
        end
      end
    end

    context 'when the new parent group is internal' do
      let_it_be(:new_parent_group, freeze: false) { create(:group, :internal, owners: user) }

      it 'does not enqueue the worker' do
        expect(::MergeRequests::DisableCollaborationOnUnauthorizedWorker)
          .not_to receive(:bulk_perform_async)

        transfer_service.execute(new_parent_group)
      end
    end

    context 'when transferring to a root group' do
      let(:group) { create(:group, :public, :nested, owners: user) }

      it 'does not enqueue the worker' do
        expect(::MergeRequests::DisableCollaborationOnUnauthorizedWorker)
          .not_to receive(:bulk_perform_async)

        transfer_service.execute(nil)
      end
    end
  end

  describe '#execute' do
    context 'when transfer succeeds' do
      let_it_be_with_reload(:group) { create(:group, :nested, owners: user) }
      let_it_be(:target) { create(:group, owners: user) }

      it 'sends transfer notification email with the old path' do
        old_path = group.full_path

        expect_next_instance_of(NotificationService) do |notification|
          expect(notification).to receive(:group_was_transferred).with(group, old_path)
        end

        transfer_service.execute(target)
      end

      it 'records a success transfer metric and duration' do
        expect(::Gitlab::Metrics::Transfers).to receive(:count_transfer)
          .with(namespace_type: 'group', result: 'success')
        expect(::Gitlab::Metrics::Transfers).to receive(:observe_transfer_duration)
          .with(duration_s: kind_of(Numeric), namespace_type: 'group')

        transfer_service.execute(target)
      end

      it 'creates a transferred activity event' do
        expect { transfer_service.execute(target) }.to change {
          Event.transferred_action.where(group: group, project: nil).count
        }.by(1)
      end

      it 'does not send notification when transfer fails' do
        expect(NotificationService).not_to receive(:new)

        transfer_service.execute(group.parent)
      end
    end

    context 'with namespace_commit_emails concerns' do
      let_it_be_with_reload(:group) { create(:group, owners: user) }
      let_it_be(:target) { create(:group, owners: user) }

      context 'when origin is a root group' do
        before do
          create_list(:namespace_commit_email, 2, namespace: group)
        end

        it 'deletes all namespace_commit_emails' do
          expect { transfer_service.execute(target) }
            .to change { group.namespace_commit_emails.count }.by(-2)
        end

        it_behaves_like 'publishes a GroupTransferedEvent'
      end

      context 'when origin is not a root group' do
        let(:group) { create(:group, parent: create(:group), owners: user) }

        it 'does not attempt to delete namespace_commit_emails' do
          expect(Users::NamespaceCommitEmail).not_to receive(:delete_for_namespace)

          transfer_service.execute(target)
        end
      end
    end
  end

  describe 'lock retries in proceed_to_transfer' do
    let_it_be_with_reload(:group) { create(:group, :public, :nested, owners: user) }
    let_it_be(:target) { create(:group, owners: user) }

    it 'uses WithLockRetries for the transaction' do
      expect_next_instance_of(Gitlab::Database::WithLockRetries) do |retries|
        expect(retries).to receive(:run).with(raise_on_exhaustion: true).and_call_original
      end

      transfer_service.execute(target)
    end

    it 'raises AttemptsExhaustedError when lock retries are exhausted' do
      lock_retries = instance_double(Gitlab::Database::WithLockRetries)
      allow(Gitlab::Database::WithLockRetries).to receive(:new).and_return(lock_retries)
      allow(lock_retries).to receive(:run)
        .and_raise(Gitlab::Database::WithLockRetries::AttemptsExhaustedError)

      expect { transfer_service.execute(target) }
        .to raise_error(Gitlab::Database::WithLockRetries::AttemptsExhaustedError)
    end
  end
end
