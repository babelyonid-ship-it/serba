# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Members::InviteAcceptedAuditor, feature_category: :groups_and_projects do
  let_it_be(:inviter) { create(:user) }
  let_it_be(:user) { create(:user) }
  let_it_be(:group) { create(:group) }
  let_it_be(:project) { create(:project, group: group) }

  describe '#execute' do
    subject(:execute) { described_class.new(member).execute }

    context 'with an accepted project invitation' do
      let_it_be(:member) do
        create(:project_member, :developer, project: project, user: user, created_by: inviter,
          invite_email: 'invited@example.com', invite_accepted_at: Time.current)
      end

      it 'audits the acceptance and who created the invitation, without the invited address' do
        expect(::Gitlab::Audit::Auditor).to receive(:audit).with(
          name: 'member_invite_accepted',
          author: user,
          scope: project,
          target: user,
          message: 'Membership invitation accepted',
          additional_details: {
            as: 'Default role: Developer',
            member_id: member.id,
            member_role_id: nil,
            member_username: user.username,
            invited_by_id: inviter.id,
            invited_by_username: inviter.username
          }
        )

        execute
      end
    end

    context 'with an accepted group invitation that has no creator' do
      let_it_be(:member) do
        create(:group_member, :maintainer, group: group, user: user,
          invite_email: 'invited@example.com', invite_accepted_at: Time.current)
      end

      it 'scopes the event to the group and leaves the inviter details empty' do
        expect(::Gitlab::Audit::Auditor).to receive(:audit).with(
          hash_including(
            name: 'member_invite_accepted',
            author: user,
            scope: group,
            target: user,
            additional_details: hash_including(
              as: 'Default role: Maintainer',
              invited_by_id: nil,
              invited_by_username: nil
            )
          )
        )

        execute
      end
    end

    context 'with an accepted invitation whose creator has been deleted' do
      let(:member) do
        create(:group_member, :maintainer, group: group, user: user, created_by_id: non_existing_record_id,
          invite_email: 'invited@example.com', invite_accepted_at: Time.current)
      end

      it 'keeps the ID of the inviter and leaves the username empty' do
        expect(::Gitlab::Audit::Auditor).to receive(:audit).with(
          hash_including(
            name: 'member_invite_accepted',
            additional_details: hash_including(
              invited_by_id: non_existing_record_id,
              invited_by_username: nil
            )
          )
        )

        execute
      end
    end
  end
end
