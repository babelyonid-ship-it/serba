# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Groups::SyncService, feature_category: :system_access do
  let_it_be(:user) { create(:user) }

  describe '#execute' do
    let_it_be(:top_level_group) { create(:group) }
    let_it_be(:group1) { create(:group, parent: top_level_group) }
    let_it_be(:group2) { create(:group, parent: top_level_group) }
    let_it_be(:member_role) do
      create(:member_role, namespace: top_level_group, base_access_level: Gitlab::Access::DEVELOPER)
    end

    let_it_be(:group_links) do
      [
        create(:saml_group_link, group: top_level_group, access_level: Gitlab::Access::GUEST),
        create(:saml_group_link, group: group1, access_level: Gitlab::Access::REPORTER),
        create(:saml_group_link, group: group1, access_level: Gitlab::Access::DEVELOPER),
        create(:saml_group_link, group: group1, access_level: Gitlab::Access::DEVELOPER, member_role: member_role)
      ]
    end

    let_it_be(:manage_group_ids) { [top_level_group.id, group1.id, group2.id] }

    subject(:sync) do
      described_class.new(
        top_level_group, user,
        group_links: group_links, manage_group_ids: manage_group_ids
      ).execute
    end

    it 'adds two new group member records' do
      expect { sync }.to change { GroupMember.count }.by(2)
    end

    it 'adds the user to top_level_group as Guest' do
      sync

      expect(top_level_group.members.find_by(user_id: user.id).access_level)
        .to eq(::Gitlab::Access::GUEST)
    end

    it 'adds the user to group1 as Developer' do
      sync

      expect(group1.members.find_by(user_id: user.id).access_level)
        .to eq(::Gitlab::Access::DEVELOPER)
    end

    it 'returns a success response' do
      expect(sync).to be_success
    end

    it 'returns sync stats as payload' do
      expect(sync.payload).to include({ added: 2, removed: 0, updated: 0 })
    end

    it 'logs an info message' do
      expect(Gitlab::AppLogger).to receive(:info).with(
        hash_including(
          action: :added,
          user_id: user.id,
          group_id: top_level_group.id,
          prior_access_level: nil,
          new_access_level: ::Gitlab::Access::GUEST,
          prior_member_role_id: nil,
          new_member_role_id: nil
        )
      )

      expect(Gitlab::AppLogger).to receive(:info).with(
        hash_including(
          action: :added,
          user_id: user.id,
          group_id: group1.id,
          prior_access_level: nil,
          new_access_level: ::Gitlab::Access::DEVELOPER,
          prior_member_role_id: nil,
          new_member_role_id: nil
        )
      )
      sync
    end

    context 'when a subgroup has no group links' do
      let_it_be(:subgroup) { create(:group, parent: group2, maintainers: user) }

      context 'when the user is a member to be removed from a parent group' do
        before_all do
          group2.add_developer(user)
        end

        it 'does not affect the subgroup member' do
          sync

          expect(subgroup.members.reload.find_by(user_id: user.id).access_level)
            .to eq(::Gitlab::Access::MAINTAINER)
        end

        it 'does not log an info message' do
          expect(Gitlab::AppLogger).not_to receive(:info)
        end
      end
    end

    describe 'custom roles', feature_category: :permissions do
      before do
        stub_licensed_features(custom_roles: true)
      end

      context 'when custom roles are enabled' do
        it 'adds the user to group1 with a custom role' do
          expect(sync.payload).to include({ added: 2, removed: 0, updated: 0 })

          member = group1.member(user)

          expect(member.access_level).to eq(::Gitlab::Access::DEVELOPER)
          expect(member.member_role).to eq(member_role)
        end

        it 'calls update_user_group_member_roles on the new members' do
          expect_next_instances_of(GroupMember, 2) do |instance|
            expect(instance).to receive(:update_user_group_member_roles)
          end

          sync
        end

        it 'logs an info message' do
          expect(Gitlab::AppLogger).to receive(:info).with(
            hash_including(
              action: :added,
              user_id: user.id,
              group_id: top_level_group.id,
              prior_access_level: nil,
              new_access_level: ::Gitlab::Access::GUEST,
              prior_member_role_id: nil,
              new_member_role_id: nil
            )
          )

          expect(Gitlab::AppLogger).to receive(:info).with(
            hash_including(
              action: :added,
              user_id: user.id,
              group_id: group1.id,
              prior_access_level: nil,
              new_access_level: ::Gitlab::Access::DEVELOPER,
              prior_member_role_id: nil,
              new_member_role_id: member_role.id
            )
          )

          sync
        end
      end

      context 'when custom roles are not enabled' do
        before do
          stub_licensed_features(custom_roles: false)
        end

        it 'adds the user to group1 without a custom role' do
          expect(sync.payload).to include({ added: 2, removed: 0, updated: 0 })

          member = group1.member(user)

          expect(member.access_level).to eq(::Gitlab::Access::DEVELOPER)
          expect(member.member_role).to be_nil
        end
      end
    end

    context 'when the user is already a member' do
      context 'with the correct access level' do
        before do
          group1.add_member(user, ::Gitlab::Access::DEVELOPER)
        end

        it 'does not change group member count' do
          expect { sync }.not_to change { group1.members.count }
        end

        it 'retains the correct access level' do
          sync

          expect(group1.members.find_by(user_id: user.id).access_level)
            .to eq(::Gitlab::Access::DEVELOPER)
        end

        it 'does not call Group find_by_id' do
          expect(Group).not_to receive(:find_by_id).with(group1.id)

          sync
        end

        it 'does not log an info message' do
          expect(Gitlab::AppLogger).not_to receive(:info)
        end
      end

      context 'with a different access level' do
        context 'when the user is not the last owner' do
          before do
            top_level_group.add_member(user, ::Gitlab::Access::MAINTAINER)
          end

          it 'does not change the group member count' do
            expect { sync }.not_to change { top_level_group.members.count }
          end

          it 'updates the access_level' do
            sync

            expect(top_level_group.members.find_by(user_id: user.id).access_level)
              .to eq(::Gitlab::Access::GUEST)
          end

          it 'returns sync stats as payload' do
            expect(sync.payload).to include({ added: 1, removed: 0, updated: 1 })
          end

          it 'does not log an info message' do
            expect(Gitlab::AppLogger).not_to receive(:info)
          end

          context 'when member promotion management is enabled' do
            let(:license) { create(:license, plan: License::ULTIMATE_PLAN) }
            let!(:member_approval) do
              create(:gitlab_subscription_member_management_member_approval, :to_maintainer, user: user)
            end

            before do
              stub_application_setting(enable_member_promotion_management: true)
              allow(License).to receive(:current).and_return(license)
              allow(::Gitlab::EventStore).to receive(:publish).and_call_original
            end

            shared_examples 'does not publish MembershipModifiedByAdminCloudEvent' do
              it 'does not publish MembershipModifiedByAdminCloudEvent' do
                expect(::Gitlab::EventStore).not_to receive(:publish).with(
                  an_instance_of(::Members::MembershipModifiedByAdminCloudEvent).and(
                    having_attributes(event_data: { member_user_id: user.id })
                  )
                )

                sync
              end
            end

            shared_examples 'publishes MembershipModifiedByAdminCloudEvent' do
              it 'publishes MembershipModifiedByAdminCloudEvent without an actor' do
                expect(::Gitlab::EventStore).to receive(:publish).with(
                  an_instance_of(::Members::MembershipModifiedByAdminCloudEvent).and(
                    having_attributes(
                      event_data: { member_user_id: user.id },
                      data: hash_excluding(:gitlab_user_id)
                    )
                  )
                )

                sync
              end
            end

            context 'when sync updates user on a non-billable access level' do
              let_it_be(:manage_group_ids) { [top_level_group.id] }

              let_it_be(:group_links) do
                [create(:saml_group_link, group: top_level_group, access_level: Gitlab::Access::GUEST)]
              end

              it_behaves_like 'does not publish MembershipModifiedByAdminCloudEvent'
            end

            context 'when sync updates user on a billable access level' do
              let_it_be(:manage_group_ids) { [top_level_group.id, group1.id] }

              let_it_be(:group_links) do
                [create(:saml_group_link, group: group1, access_level: Gitlab::Access::DEVELOPER)]
              end

              before do
                group1.add_member(user, ::Gitlab::Access::GUEST)
              end

              context 'when there are pending promotions' do
                it_behaves_like 'publishes MembershipModifiedByAdminCloudEvent'
              end

              context 'when there are no pending promotions' do
                let!(:member_approval) { nil }

                it_behaves_like 'does not publish MembershipModifiedByAdminCloudEvent'
              end
            end
          end
        end

        context 'when the user is the last owner' do
          before do
            top_level_group.add_member(user, ::Gitlab::Access::OWNER)
          end

          it 'does not change the group member count' do
            expect { sync }.not_to change { top_level_group.members.count }
          end

          it 'does not update the access_level' do
            sync

            expect(top_level_group.members.find_by(user_id: user.id).access_level)
              .to eq(::Gitlab::Access::OWNER)
          end

          it 'returns sync stats as payload' do
            expect(sync.payload).to include({ added: 0, removed: 0, updated: 0 })
          end
        end
      end

      context 'with a custom role' do
        let_it_be(:member_role) do
          create(:member_role, namespace: top_level_group, base_access_level: ::Gitlab::Access::GUEST)
        end

        let(:member) { top_level_group.member(user) }

        before do
          stub_licensed_features(custom_roles: true)
          top_level_group.add_member(user, ::Gitlab::Access::GUEST, member_role_id: member_role.id)
        end

        it 'retains the correct access level, but removes the member_role connection' do
          expect(sync.payload).to include({ added: 1, removed: 0, updated: 1 })

          expect(member.access_level).to eq(::Gitlab::Access::GUEST)
          expect(member.member_role).to be_nil
        end

        it 'updates the user\'s user_group_member_roles' do
          allow(::Authz::UserGroupMemberRoles::UpdateForGroupWorker).to receive(:perform_async)

          sync.payload

          expect(::Authz::UserGroupMemberRoles::UpdateForGroupWorker).to have_received(:perform_async).with(member.id)
        end
      end

      context 'when a group has no group links' do
        shared_examples 'removes the member' do
          before do
            group2.add_member(user, ::Gitlab::Access::DEVELOPER)
          end

          it 'reduces group member count by 1' do
            expect { sync }.to change { group2.members.count }.by(-1)
          end

          it 'removes the matching user' do
            sync

            expect(group2.members.pluck(:user_id)).not_to include(user.id)
          end

          it 'returns sync stats as payload' do
            expect(sync.payload).to include({ added: 2, removed: 1, updated: 0 })
          end
        end

        shared_examples 'retains the member' do
          before do
            group2.add_member(user, ::Gitlab::Access::REPORTER)
          end

          it 'does not change the group member count' do
            expect { sync }.not_to change { group2.members.count }
          end

          it 'retains the correct access level' do
            sync

            expect(group2.members.find_by(user_id: user.id).access_level)
              .to eq(::Gitlab::Access::REPORTER)
          end
        end

        context 'when manage_group_ids is present' do
          let_it_be(:manage_group_ids) { [group2.id] }

          it_behaves_like 'removes the member'

          context 'when the member has minimal access' do
            before do
              stub_licensed_features(minimal_access_role: true)
              group2.add_member(user, ::Gitlab::Access::MINIMAL_ACCESS)
            end

            it 'removes the minimal access member' do
              sync

              expect(group2.all_group_members.find_by(user_id: user.id)).to be_nil
            end
          end
        end

        context 'in a group that is not managed' do
          let_it_be(:manage_group_ids) { [top_level_group.id, group1.id] }

          it_behaves_like 'retains the member'
        end

        context 'when no groups are managed' do
          let_it_be(:manage_group_ids) { [] }

          it_behaves_like 'retains the member'
        end
      end
    end

    describe 'authorized projects refresh', feature_category: :permissions do
      let(:high) { UserProjectAccessChangedService::HIGH_PRIORITY }
      let(:medium) { UserProjectAccessChangedService::MEDIUM_PRIORITY }

      def expect_single_refresh(priority)
        expect(AuthorizedProjectsWorker).not_to receive(:new)
        expect_next_instance_of(UserProjectAccessChangedService, user.id) do |service|
          expect(service).to receive(:execute).with(priority: priority)
        end
      end

      context 'when the sync only adds memberships' do
        it 'refreshes once at medium priority' do
          expect_single_refresh(medium)

          expect(sync.payload).to include(added: 2, removed: 0)
        end

        context 'when the memberships are not created' do
          before do
            allow(Members::Groups::CreatorService).to receive(:add_member) { GroupMember.new }
          end

          it 'does not refresh' do
            expect(UserProjectAccessChangedService).not_to receive(:new)

            expect(sync.payload).to include(added: 0, removed: 0)
          end

          context 'when the sync also removes a membership' do
            before do
              create(:group_member, :maintainer, group: group2, user: user)
            end

            it 'refreshes once at high priority' do
              expect_single_refresh(high)

              expect(sync.payload).to include(added: 0, removed: 1)
            end
          end
        end

        context 'when one membership is created and another is not' do
          before do
            allow(Members::Groups::CreatorService).to receive(:add_member).and_call_original
            allow(Members::Groups::CreatorService).to receive(:add_member)
              .with(group1, any_args) { GroupMember.new }
          end

          it 'refreshes once at medium priority' do
            expect_single_refresh(medium)

            expect(sync.payload).to include(added: 1, removed: 0)
          end
        end

        context 'when a membership is saved and then the add raises' do
          before do
            allow(Members::Groups::CreatorService).to receive(:add_member).and_wrap_original do |add, *args, **kwargs|
              add.call(*args, **kwargs)

              raise ActiveRecord::QueryCanceled
            end
          end

          it 'still refreshes at medium priority' do
            expect_single_refresh(medium)

            expect { sync }.to raise_error(ActiveRecord::QueryCanceled)
            expect(group1.member?(user)).to be(true)
          end
        end

        context 'when an add updates a record the sync did not count as a membership' do
          before do
            create(:group_member, :developer, :access_request, group: group1, user: user)
          end

          it 'refreshes once at high priority' do
            expect_single_refresh(high)

            sync
          end
        end
      end

      context 'when the sync only updates an access level' do
        before do
          group1.add_member(user, Gitlab::Access::REPORTER)
          top_level_group.add_member(user, Gitlab::Access::GUEST)
        end

        it 'refreshes once at high priority' do
          expect_single_refresh(high)

          expect(sync.payload).to include(added: 0, updated: 1, removed: 0)
        end

        context 'when the update raises' do
          before do
            allow(Members::Groups::CreatorService).to receive(:add_member).and_raise(ActiveRecord::QueryCanceled)
          end

          it 'still refreshes at high priority' do
            expect_single_refresh(high)

            expect { sync }.to raise_error(ActiveRecord::QueryCanceled)
          end
        end
      end

      context 'when the sync removes a membership' do
        before do
          group2.add_member(user, Gitlab::Access::MAINTAINER)
        end

        it 'refreshes once at high priority' do
          expect_single_refresh(high)

          expect(sync.payload).to include(added: 2, removed: 1)
        end

        context 'when it only removes memberships' do
          let(:group_links) { [] }

          it 'refreshes once at high priority' do
            expect_single_refresh(high)

            expect(sync.payload).to include(added: 0, removed: 1)
          end
        end

        context 'when a later membership change raises' do
          before do
            allow(Members::Groups::CreatorService).to receive(:add_member).and_raise(ActiveRecord::QueryCanceled)
          end

          it 'still refreshes after the removal' do
            expect_single_refresh(high)

            expect { sync }.to raise_error(ActiveRecord::QueryCanceled)
            expect(group2.member?(user)).to be(false)
          end
        end

        context 'when the sync runs inside a transaction' do
          it 'refreshes only after the transaction commits' do
            allow(UserProjectAccessChangedService).to receive(:new).and_call_original

            ApplicationRecord.transaction do
              sync

              expect(UserProjectAccessChangedService).not_to have_received(:new)
            end

            expect(UserProjectAccessChangedService).to have_received(:new).with(user.id).once
          end

          it 'does not refresh when the transaction rolls back' do
            expect(UserProjectAccessChangedService).not_to receive(:new)

            ApplicationRecord.transaction do
              sync

              raise ActiveRecord::Rollback
            end
          end
        end

        context 'with a project in the removed group', :sidekiq_inline do
          let_it_be(:project) { create(:project, group: group2) }
          let(:group_links) { [] }

          it 'removes the project authorization' do
            expect { sync }.to change { user.project_authorizations.for_project(project).exists? }.from(true).to(false)
          end
        end
      end

      context 'when no memberships change' do
        let(:manage_group_ids) { [] }
        let(:group_links) { [] }

        it 'does not refresh' do
          expect(UserProjectAccessChangedService).not_to receive(:new)

          sync
        end
      end

      context 'when the sync runs for a subgroup' do
        subject(:sync) do
          described_class.new(group1, user, group_links: group_links, manage_group_ids: [group1.id]).execute
        end

        it 'refreshes once' do
          expect_single_refresh(medium)

          sync
        end
      end
    end

    describe 'audit events' do
      let_it_be(:group_links) do
        [create(:saml_group_link, group: group1, access_level: Gitlab::Access::DEVELOPER)]
      end

      let_it_be(:manage_group_ids) { [group1.id] }

      before do
        stub_licensed_features(extended_audit_events: true)
      end

      def group_events(event_name)
        AuditEventReader.by_entity('Group', group1.id).select { |event| event.details[:event_name] == event_name }
      end

      context 'when the sync adds a membership' do
        it 'records a member_created event from the system that gives group sync as the reason', :aggregate_failures do
          expect { sync }.to change { AuditEventReader.count }.by(1)

          event = group_events('member_created').first

          expect(event.author_name).to eq('(System)')
          expect(event.details).to include(
            target_id: user.id,
            target_details: user.name,
            custom_message: 'Membership created',
            add: 'user_access',
            as: 'Default role: Developer',
            member_id: group1.member(user).id,
            member_role_id: nil,
            expires_at: nil,
            system_event: true,
            reason: 'Group sync'
          )
        end

        context 'when the sync runs inside a transaction that rolls back' do
          it 'does not keep the audit event' do
            expect do
              ApplicationRecord.transaction do
                sync

                raise ActiveRecord::Rollback
              end
            end.not_to change { AuditEventReader.count }
          end
        end

        context 'when admin audit log is licensed and the synced user has signed in before' do
          let(:user) { create(:user, current_sign_in_ip: '198.51.100.7') }

          before do
            stub_licensed_features(admin_audit_log: true, extended_audit_events: true)
          end

          it "does not record the synced user's last sign-in IP address" do
            sync

            expect(group_events('member_created').first.ip_address).to be_nil
          end
        end

        context 'when audit events are not licensed' do
          before do
            stub_licensed_features(admin_audit_log: false, audit_events: false, extended_audit_events: false)
          end

          it 'does not record an audit event' do
            expect { sync }.not_to change { AuditEventReader.count }
          end
        end
      end

      context 'when the group link assigns a custom role' do
        let_it_be(:group_links) do
          [create(:saml_group_link, group: group1, access_level: Gitlab::Access::DEVELOPER, member_role: member_role)]
        end

        before do
          stub_licensed_features(custom_roles: true, extended_audit_events: true)
        end

        it 'records the custom role' do
          sync

          expect(group_events('member_created').first.details).to include(
            as: "Custom role: #{member_role.name}",
            member_role_id: member_role.id
          )
        end

        context 'when the user already has the base role' do
          before do
            group1.add_member(user, Gitlab::Access::DEVELOPER)
          end

          it 'records the change to the custom role' do
            sync

            expect(group_events('member_updated').first.details).to include(
              from: 'Default role: Developer',
              to: "Custom role: #{member_role.name}",
              member_role_id: member_role.id
            )
          end
        end
      end

      context 'when the sync changes an access level' do
        before do
          group1.add_member(user, Gitlab::Access::MAINTAINER)
        end

        it 'records a member_updated event from the system with the previous and new role', :aggregate_failures do
          expect { sync }.to change { AuditEventReader.count }.by(1)

          event = group_events('member_updated').first

          expect(event.author_name).to eq('(System)')
          expect(event.details).to include(
            target_id: user.id,
            target_details: user.name,
            custom_message: 'Membership updated',
            change: 'access_level',
            from: 'Default role: Maintainer',
            to: 'Default role: Developer',
            expiry_from: nil,
            expiry_to: nil,
            as: 'Default role: Developer',
            member_id: group1.member(user).id,
            member_role_id: nil,
            system_event: true,
            reason: 'Group sync'
          )
        end

        context 'when the membership has an expiry date' do
          let(:expires_at) { 1.month.from_now.to_date }

          before do
            group1.members.find_by(user_id: user.id).update!(expires_at: expires_at)
          end

          it 'records the previous expiry and the cleared one' do
            sync

            expect(group_events('member_updated').first.details).to include(expiry_from: expires_at, expiry_to: nil)
          end
        end
      end

      context 'when the membership already has the synced role' do
        before do
          group1.add_member(user, Gitlab::Access::DEVELOPER)
        end

        it 'does not record an audit event' do
          expect { sync }.not_to change { AuditEventReader.count }
        end
      end

      context 'when the membership cannot be updated' do
        before do
          group1.add_member(user, Gitlab::Access::MAINTAINER)
          top_level_group.add_member(user, Gitlab::Access::MAINTAINER)
        end

        it 'treats the rejected update as no change', :aggregate_failures do
          allow(Gitlab::AppLogger).to receive(:info).and_call_original
          expect(Gitlab::AppLogger).not_to receive(:info).with(hash_including(class: described_class.name))

          result = nil

          expect { result = sync }.not_to change { AuditEventReader.count }

          expect(result.payload).to include(added: 0, removed: 0, updated: 0)
          expect(group1.member(user).access_level).to eq(Gitlab::Access::MAINTAINER)
        end
      end

      context 'when the sync accepts an access request' do
        before do
          create(:group_member, :access_request, group: group1, user: user)
        end

        it 'records only the event for the accepted request' do
          expect { sync }.to change { AuditEventReader.count }.by(1)

          expect(AuditEventReader.last.details).to include(event_name: 'member_created').and exclude(:reason)
        end
      end
    end

    context 'when the user has an access request' do
      before do
        create(:group_member, :access_request, group: group1, user: user)
      end

      it 'accepts the access request successfully' do
        expect(group1.members.find_by(user_id: user.id)).to be_nil

        sync

        expect(group1.members.find_by(user_id: user.id).access_level)
          .to eq(::Gitlab::Access::DEVELOPER)
      end

      it 'does not log an info message' do
        expect(Gitlab::AppLogger).not_to receive(:info)
      end
    end
  end

  shared_examples 'adds users with the configured access level' do
    it 'adds users with the configured access level' do
      expect(sync).to be_success
      expect(sync.payload[:added]).to eq(1)

      expect(group.all_group_members.find_by(user_id: user.id).access_level)
        .to eq(Gitlab::Access::GUEST)
    end
  end

  context 'with BSO (Block Seat Overages) enabled' do
    let(:group) { create(:group) }
    let(:group_links) do
      [
        create(:saml_group_link, group: group, access_level: Gitlab::Access::GUEST)
      ]
    end

    let(:manage_group_ids) { [group.id] }

    subject(:sync) do
      described_class.new(
        group, user,
        group_links: group_links, manage_group_ids: manage_group_ids
      ).execute
    end

    before do
      stub_saas_features(gitlab_com_subscriptions: false)
      stub_licensed_features(minimal_access_role: true)
    end

    context 'without available seats' do
      before do
        allow(GitlabSubscriptions::MemberManagement::BlockSeatOverages)
          .to receive_messages(
            block_seat_overages?: true,
            seats_available_for?: false
          )
      end

      it 'adds the user with MINIMAL_ACCESS instead of the configured access level' do
        expect(sync).to be_success
        expect(sync.payload[:added]).to eq(1)

        group_member = group.all_group_members.find_by(user_id: user.id)

        expect(group_member).not_to be_nil, "User should be added to group"
        expect(group_member.access_level).to eq(Gitlab::Access::MINIMAL_ACCESS)
      end

      it 'logs BSO adjustment when access level is downgraded' do
        allow(Gitlab::AppLogger).to receive(:info).and_call_original

        expect(Gitlab::AppLogger).to receive(:info).with(
          hash_including(
            message: 'Group membership access level adjusted due to BSO seat limits',
            group_id: group.id,
            user_id: user.id,
            requested_access_level: Gitlab::Access::GUEST,
            adjusted_access_level: Gitlab::Access::MINIMAL_ACCESS
          )
        )

        sync
      end

      it 'tracks minimal access provisioning', :clean_gitlab_redis_shared_state, :freeze_time do
        sync

        ::Gitlab::Redis::SharedState.with do |redis|
          instance_key = "seat_aware_provisioning:instance:{#{Date.current.iso8601}}"
          expect(redis.sismember(instance_key, user.id.to_s)).to be true
        end
      end

      it 'audits minimal access role adjustment' do
        sync

        audit_event = AuditEventReader.find_by(
          target_id: user.id, event_name: 'group_minimal_access_role_adjusted_seat_limit'
        )

        expect(audit_event.entity).to eq(group)
        expect(audit_event.details[:user_id]).to eq(user.id)
        expect(audit_event.details[:requested_access_level]).to eq(Gitlab::Access::GUEST)
      end

      context 'when the sync lowers an existing subgroup member to Minimal Access' do
        let(:subgroup) { create(:group, parent: group) }
        let(:group_links) { [create(:saml_group_link, group: subgroup, access_level: Gitlab::Access::GUEST)] }
        let(:manage_group_ids) { [subgroup.id] }

        before do
          subgroup.add_member(user, Gitlab::Access::DEVELOPER)
        end

        it 'treats the rejected update as no change', :aggregate_failures do
          allow(::Gitlab::Audit::Auditor).to receive(:audit).and_call_original
          expect(::Gitlab::Audit::Auditor).not_to receive(:audit)
            .with(hash_including(name: 'group_minimal_access_role_adjusted_seat_limit'))

          expect(sync.payload[:updated]).to eq(0)
          expect(subgroup.members.find_by(user_id: user.id).access_level).to eq(Gitlab::Access::DEVELOPER)
        end
      end
    end

    context 'with available seats' do
      before do
        allow(GitlabSubscriptions::MemberManagement::BlockSeatOverages)
          .to receive_messages(
            block_seat_overages?: true,
            seats_available_for?: true
          )
      end

      it_behaves_like 'adds users with the configured access level'

      it 'does not log BSO adjustment' do
        expect(Gitlab::AppLogger).not_to receive(:info).with(
          hash_including(message: 'Group membership access level adjusted due to BSO seat limits')
        )

        sync
      end

      it 'does not track minimal access provisioning', :clean_gitlab_redis_shared_state, :freeze_time do
        sync

        ::Gitlab::Redis::SharedState.with do |redis|
          instance_key = "seat_aware_provisioning:instance:{#{Date.current.iso8601}}"
          expect(redis.sismember(instance_key, user.id.to_s)).to be false
        end
      end
    end

    context 'when BSO is not enabled' do
      before do
        allow(GitlabSubscriptions::MemberManagement::BlockSeatOverages)
          .to receive(:block_seat_overages?).and_return(false)
      end

      it_behaves_like 'adds users with the configured access level'
    end
  end
end
