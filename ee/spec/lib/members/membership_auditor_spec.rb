# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Members::MembershipAuditor, feature_category: :permissions do
  let(:group) { build_stubbed(:group) }
  let(:author) { build_stubbed(:user) }
  let(:member) { build_stubbed(:group_member, :developer, group: group) }

  let(:auditor) { described_class.new(member, author: author) }

  describe '#audit_created' do
    let(:expected_context) do
      {
        name: 'member_created',
        author: author,
        scope: group,
        target: member.user,
        target_details: member.user.name,
        message: 'Membership created',
        additional_details: {
          add: 'user_access',
          as: 'Default role: Developer',
          member_id: member.id,
          member_role_id: nil,
          expires_at: nil,
          member_username: member.user.username
        }
      }
    end

    it 'audits the new membership' do
      expect(::Gitlab::Audit::Auditor).to receive(:audit).with(expected_context)

      auditor.audit_created
    end

    context 'with additional details' do
      let(:auditor) { described_class.new(member, author: author, additional_details: { reason: 'Group sync' }) }

      it 'merges them into the event details' do
        expect(::Gitlab::Audit::Auditor).to receive(:audit).with(
          hash_including(additional_details: expected_context[:additional_details].merge(reason: 'Group sync'))
        )

        auditor.audit_created
      end
    end

    context 'without an author' do
      let(:auditor) { described_class.new(member, author: nil) }

      it 'attributes the event to the system' do
        expect(::Gitlab::Audit::Auditor).to receive(:audit).with(
          hash_including(
            author: an_object_having_attributes(class: ::Gitlab::Audit::UnauthenticatedAuthor, name: '(System)')
          )
        )

        auditor.audit_created
      end
    end

    context 'when the member is an invitation without a user' do
      let(:member) { build_stubbed(:group_member, :invited, group: group) }

      it 'audits with a null target and records the invited address' do
        expect(::Gitlab::Audit::Auditor).to receive(:audit) do |context|
          expect(context).to include(
            target: an_instance_of(::Gitlab::Audit::NullTarget),
            target_details: member.invite_email
          )
          expect(context[:additional_details]).to include(invite_email: member.invite_email)
          expect(context[:additional_details]).not_to have_key(:member_username)
        end

        auditor.audit_created
      end
    end
  end

  describe '#audit_updated' do
    let(:old_expiry) { 2.days.from_now.to_date }

    it 'audits the change with the previous role and expiry' do
      expect(::Gitlab::Audit::Auditor).to receive(:audit).with(
        {
          name: 'member_updated',
          author: author,
          scope: group,
          target: member.user,
          target_details: member.user.name,
          message: 'Membership updated',
          additional_details: {
            change: 'access_level',
            from: 'Default role: Maintainer',
            to: 'Default role: Developer',
            expiry_from: old_expiry,
            expiry_to: nil,
            as: 'Default role: Developer',
            member_id: member.id,
            member_role_id: nil
          }
        }
      )

      auditor.audit_updated(old_access_level: 'Default role: Maintainer', old_expiry: old_expiry)
    end

    context 'when the member is an invitation without a user' do
      let(:member) { build_stubbed(:group_member, :invited, group: group) }

      it 'audits with a null target' do
        expect(::Gitlab::Audit::Auditor).to receive(:audit).with(
          hash_including(
            target: an_instance_of(::Gitlab::Audit::NullTarget),
            target_details: 'Updated Member'
          )
        )

        auditor.audit_updated(old_access_level: 'Default role: Maintainer', old_expiry: nil)
      end
    end
  end
end
