# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Members::AcceptInviteService, feature_category: :groups_and_projects do
  let_it_be_with_reload(:user) { create(:user) }
  let_it_be(:project) { create(:project) }

  let(:invite_email) { user.email }
  let(:member) { create(:project_member, :developer, :invited, project: project, invite_email: invite_email) }
  let(:event_name) { 'member_invite_accepted' }

  subject(:execute) { described_class.new(user, member: member).execute }

  before do
    stub_licensed_features(admin_audit_log: true, audit_events: true, extended_audit_events: true)
  end

  describe '#execute' do
    context 'when the invitation is accepted' do
      it 'records an audit event for the accepted invitation', :aggregate_failures do
        expect { execute }.to change { AuditEventReader.where(event_name: event_name).count }.by(1)

        audit_event = AuditEventReader.find_by(event_name: event_name)

        expect(audit_event.author).to eq(user)
        expect(audit_event.entity).to eq(project)
        expect(audit_event.target_id).to eq(user.id)
        expect(audit_event.details).to include(
          as: 'Default role: Developer',
          member_id: member.id
        )
        expect(audit_event.details).not_to have_key(:invite_email)
      end
    end

    context 'when the invitation was sent to a different email address' do
      let(:invite_email) { 'someone-else@example.com' }

      it 'does not record an audit event', :aggregate_failures do
        expect { execute }.not_to change { AuditEventReader.where(event_name: event_name).count }

        expect(execute).to be_error
      end
    end
  end
end
