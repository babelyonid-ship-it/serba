# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Organizations::OrganizationUsers::DestroyService, feature_category: :organization do
  describe '#execute', :aggregate_failures do
    let_it_be(:organization) { create(:organization) }
    let_it_be(:current_user) { create(:organization_owner, organization: organization).user }
    let_it_be(:user) { create(:user) }

    let!(:organization_user) { create(:organization_user, organization: organization, user: user) }
    let(:removal_events) { AuditEvents::InstanceAuditEvent.where(event_name: 'organization_user_removed') }

    subject(:response) { described_class.new(organization_user, current_user: current_user).execute }

    before do
      stub_licensed_features(admin_audit_log: true)
    end

    it 'records the actor, removed user and organization even without group or project memberships' do
      expect { response }.to change { removal_events.count }.by(1)

      expect(response).to be_success
      event = removal_events.sole
      expect(event.author_id).to eq(current_user.id)
      expect(event.details).to include(
        target_type: 'User',
        target_id: user.id,
        organization_id: organization.id,
        organization_name: organization.name,
        removed_memberships_count: 0
      )
    end

    context 'with direct group and project memberships' do
      before do
        create(:group, organization: organization).add_developer(user)
        create(:project, organization: organization).add_developer(user)
      end

      it 'records one organization removal event with the total number of memberships removed' do
        expect { response }.to change { removal_events.count }.by(1)

        expect(response).to be_success
        expect(removal_events.sole.details[:removed_memberships_count]).to eq(2)
      end

      it 'records the reason for both membership removals' do
        expect(response).to be_success

        group_event = AuditEvents::GroupAuditEvent.where(event_name: 'member_destroyed').sole
        project_event = AuditEvents::ProjectAuditEvent.where(event_name: 'member_destroyed').sole

        expect(group_event.details[:reason]).to eq('Part of an organization user removal request')
        expect(project_event.details[:reason]).to eq('Part of an organization user removal request')
      end
    end

    context 'when a membership removal fails after another succeeds' do
      before do
        2.times { create(:group, organization: organization).add_developer(user) }

        attempts = 0
        allow_next_instances_of(::Members::DestroyService, 2) do |service|
          attempts += 1
          allow(service).to receive(:execute) if attempts == 2
        end
      end

      it 'audits only the successful group removal and keeps the organization user' do
        expect { response }.not_to change { removal_events.count }

        expect(response.reason).to eq(:membership_removal_failed)
        expect(organization_user.reload).to be_persisted

        event = AuditEvents::GroupAuditEvent.where(event_name: 'member_destroyed').sole
        expect(event.details[:reason]).to eq('Part of an organization user removal request')
      end
    end

    context 'when the organization user cannot be destroyed' do
      before do
        allow(organization_user).to receive(:destroy!).and_raise(ActiveRecord::RecordNotDestroyed)
      end

      it 'does not record a removal event' do
        expect { response }.not_to change { removal_events.count }

        expect(response).to be_error
      end
    end
  end
end
