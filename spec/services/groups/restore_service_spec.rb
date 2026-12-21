# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Groups::RestoreService, feature_category: :groups_and_projects do
  let(:user) { create(:user) }
  let(:group) do
    create(:group, :deletion_scheduled).tap do |g|
      g.update!(path: "group-1-deletion_scheduled-#{g.id}", name: "Group1 Name-deletion_scheduled-#{g.id}")
    end
  end

  subject(:execute) { described_class.new(group, user).execute }

  context 'when restoring group' do
    context 'with a user that can admin the group' do
      before do
        group.add_owner(user)
      end

      context 'for a group that has been marked for deletion' do
        it 'removes the mark for deletion' do
          execute

          expect(group.deletion_schedule).to be_nil
          expect(group.self_deletion_scheduled_deletion_created_on).to be_nil
          expect(group.deleting_user).to be_nil
        end

        it 'returns success' do
          result = execute

          expect(result).to be_success
        end

        context 'when the original group path is not taken' do
          it 'renames the group back to its original path' do
            expect { execute }.to change { group.path }.from("group-1-deletion_scheduled-#{group.id}").to("group-1")
          end

          it 'renames the group back to its original name' do
            expect { execute }.to change { group.name }.from("Group1 Name-deletion_scheduled-#{group.id}")
              .to("Group1 Name")
          end
        end

        context 'when the original group name has been taken' do
          before do
            create(:group, path: 'group-1', name: 'Group1 Name')
          end

          it 'renames the group back to its original path with a suffix' do
            expect { execute }.to change { group.path }
              .from("group-1-deletion_scheduled-#{group.id}")
              .to(/group-1-[a-zA-Z0-9]{5}/)
          end

          it 'renames the group back to its original name with a suffix' do
            expect { execute }.to change { group.name }.from("Group1 Name-deletion_scheduled-#{group.id}")
              .to(/Group1 Name-[a-zA-Z0-9]{5}/)
          end

          it 'uses the same suffix for both the path and name' do
            execute

            path_suffix = group.path.split('-')[-1]
            name_suffix = group.name.split('-')[-1]

            expect(path_suffix).to eq(name_suffix)
          end
        end

        context "when the original group path does not contain the -deletion_scheduled- suffix" do
          let(:group) do
            create(:group, :deletion_scheduled)
          end

          it 'renames the group back to its original path' do
            expect { execute }.not_to change { group.path }
          end

          it 'renames the group back to its original name' do
            expect { execute }.not_to change { group.name }
          end
        end

        context 'when group state is deletion_scheduled' do
          before do
            group.update!(state: :deletion_scheduled)
          end

          it 'changes the state of the group' do
            expect { execute }.to change { group.state }
              .from('deletion_scheduled')
              .to('ancestor_inherited')
          end
        end

        context 'when group renaming fails' do
          before do
            allow_next_instance_of(Groups::UpdateService) do |group_update_service|
              allow(group_update_service).to receive(:execute).and_return(false)
              allow(group).to receive_message_chain(:errors, :full_messages)
                .and_return(['error message'])
            end
          end

          it 'returns error' do
            result = execute

            expect(result).to be_error
            expect(result.message).to eq('error message')
          end
        end

        context 'when cancel_deletion fails' do
          before do
            allow(group).to receive(:cancel_deletion).and_return(false)
          end

          it 'returns error' do
            result = execute

            expect(result).to be_error
            expect(result.message).to eq('Could not restore the group')
          end
        end

        context 'when deletion_schedule.destroy fails' do
          before do
            deletion_schedule = instance_double(GroupDeletionSchedule, destroy: false)
            allow(group).to receive(:deletion_schedule).and_return(deletion_schedule)
          end

          it 'returns error' do
            result = execute

            expect(result).to be_error
            expect(result.message).to eq('Could not restore the group')
          end
        end
      end

      context 'when the group is deletion is in progress' do
        let(:group) { create(:group, :deletion_scheduled, owners: [user]) }

        before do
          # Legacy requirement that must be removed after we rollout the feature flag
          stub_feature_flags(replace_group_deletion_schedule: false)
          create(:group_deletion_schedule, group: group, deleting_user: user)
          # Ends here

          group.start_deletion!(transition_user: user)
        end

        it 'returns error' do
          result = execute

          expect(result).to be_error
          expect(result.message).to eq('Group deletion is in progress')
        end
      end

      context 'for a group that has not been marked for deletion' do
        let(:group) { create(:group) }

        it 'does not change the attributes associated with delayed deletion' do
          execute

          expect(group.self_deletion_scheduled_deletion_created_on).to be_nil
          expect(group.deleting_user).to be_nil
        end

        it 'returns error' do
          result = execute

          expect(result).to be_error
          expect(result.message).to eq('Group has not been marked for deletion')
        end
      end

      context 'for a group that inherited deletion_scheduled from an ancestor' do
        let(:group) { create(:group) }

        before do
          group.update!(state: :deletion_scheduled)
        end

        it 'returns error' do
          result = execute

          expect(result).to be_error
          expect(result.message).to eq('Group has not been marked for deletion')
        end
      end

      it 'logs the restore' do
        allow(Gitlab::AppLogger).to receive(:info)
        expect(::Gitlab::AppLogger).to receive(:info)
          .with("User #{user.id} restored group #{group.full_path.sub(described_class::DELETED_SUFFIX_REGEX, '')}")

        execute
      end
    end

    context 'with a user that cannot admin the group' do
      it 'does not restore the group' do
        execute

        expect(group).to be_self_deletion_scheduled
      end

      it 'returns error' do
        result = execute

        expect(result).to be_error
        expect(result.message).to eq('You are not authorized to perform this action')
      end
    end

    context 'when the parent was scheduled for deletion after the group' do
      let_it_be(:owner) { create(:user) }
      let_it_be_with_reload(:parent) { create(:group, owners: [owner]) }
      let_it_be_with_reload(:group) { create(:group, parent: parent, path: 'subgroup', name: 'Subgroup') }
      let_it_be_with_reload(:descendant) { create(:group, parent: group) }

      subject(:execute) { described_class.new(group, owner).execute }

      before do
        allow(Namespaces::StatePropagationWorker).to receive(:perform_async) do |namespace_id|
          Namespaces::StatePropagationWorker.new.perform(namespace_id)
        end

        group.archive!(transition_user: owner)
        Groups::MarkForDeletionService.new(group.reload, owner).execute
        Groups::MarkForDeletionService.new(parent, owner).execute
        group.reload
      end

      it 'restores the group without its own deletion schedule', :aggregate_failures do
        expect(execute).to be_success

        group.reload
        expect(group.path).to eq('subgroup')
        expect(group.deletion_schedule).to be_nil
        expect(group.deletion_scheduled_at).to be_nil
        expect(group.state_metadata).not_to have_key('deletion_scheduled_by_user_id')
        expect(group).not_to be_self_deletion_scheduled
      end

      it 'keeps the group and its descendants scheduled for deletion with the parent', :aggregate_failures do
        execute

        expect(group.reload.state_name).to eq(:deletion_scheduled)
        expect(descendant.reload.state_name).to eq(:deletion_scheduled)
      end

      it 'moves the group and its descendants back when the parent is restored', :aggregate_failures do
        execute
        described_class.new(parent.reload, owner).execute

        expect(group.reload.state_name).to eq(:archived)
        expect(descendant.reload.state_name).to eq(:archived)
      end

      context 'when the parent is restored after the group is loaded' do
        before do
          group.parent
          described_class.new(Group.find(parent.id), owner).execute
        end

        it 'restores the state the group had before deletion', :aggregate_failures do
          expect(execute).to be_success

          group.reload
          expect(group.state_name).to eq(:archived)
          expect(group).not_to be_self_deletion_scheduled
        end
      end

      context 'when the state propagation outbox is disabled' do
        before do
          stub_feature_flags(namespace_state_propagation_outbox: false)
        end

        it 'restores the state the group had before deletion' do
          execute

          expect(group.reload.state_name).to eq(:archived)
        end
      end
    end
  end
end

# Needs real concurrent connections, so it uses the :delete strategy and no let_it_be.
RSpec.describe Groups::RestoreService, 'state propagation lock', :delete, feature_category: :groups_and_projects do
  let!(:user) { create(:user) }
  let!(:group) do
    create(:group, :deletion_scheduled, owners: [user]).tap do |g|
      g.update!(path: "group-1-deletion_scheduled-#{g.id}", name: "Group1 Name-deletion_scheduled-#{g.id}")
    end
  end

  it_behaves_like 'takes the state propagation lock just before commit' do
    let(:hierarchy_namespace) { group }
    let(:locked_namespace) { group }
    let(:transition) do
      service = described_class.new(group, user)
      -> { service.execute.success? }
    end
  end

  context 'when the parent restore commits while the subgroup restore waits for the lock' do
    include Database::BlockedSessionHelpers

    let!(:parent) { create(:group, owners: [user]) }
    let!(:subgroup) { create(:group, parent: parent) }

    before do
      Groups::MarkForDeletionService.new(subgroup, user).execute
      Groups::MarkForDeletionService.new(parent, user).execute
    end

    it 'reads the parent state after the parent restore commits', :aggregate_failures do
      held = Queue.new
      release = Queue.new
      group_to_restore = Group.find(subgroup.id)
      group_to_restore.parent

      holder = Thread.new do
        ApplicationRecord.transaction do
          take_state_propagation_lock(parent)
          held << backend_pid
          release.pop(timeout: 10)
          Group.find(parent.id).cancel_deletion(transition_user: user)
        end
      end
      holder_pid = held.pop(timeout: 10)
      raise 'the hierarchy lock was not taken' unless holder_pid

      waiter = Thread.new { described_class.new(group_to_restore, user).execute.success? }
      wait_until_a_session_is_blocked_by(holder_pid)
      release << true
      holder.join(10)

      expect(waiter.value).to be(true)
      expect(subgroup.reload.state_name).to eq(:ancestor_inherited)
      expect(subgroup).not_to be_self_deletion_scheduled
    ensure
      release << true
      [holder, waiter].compact.each { |thread| thread.join(10) }
    end
  end
end
