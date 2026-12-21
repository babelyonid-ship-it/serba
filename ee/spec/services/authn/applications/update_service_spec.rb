# frozen_string_literal: true

require 'spec_helper'

RSpec.describe ::Authn::Applications::UpdateService, feature_category: :system_access do
  let_it_be(:user) { create(:user) }
  let(:application) { create(:oauth_application, owner: user, name: 'Original') }

  let(:params) { { name: 'Updated App' } }

  subject(:service) { described_class.new(user, application, params) }

  describe '#execute' do
    context 'when audit events feature is enabled' do
      before do
        stub_licensed_features(extended_audit_events: true)
        application # Force eager evaluation so its creation audit events aren't counted
      end

      it 'records one audit event with the changed attributes', :aggregate_failures do
        expect { service.execute }.to change { AuditEventReader.count }.by(1)

        event = AuditEventReader.last
        expect(event).to have_attributes(entity_type: 'User', entity_id: user.id, author_id: user.id)
        expect(event.details).to include(
          event_name: 'oauth_application_updated',
          changes: { name: { from: 'Original', to: 'Updated App' } }
        )
      end

      context 'when update fails' do
        let(:params) { { name: '' } }

        it 'does not create an audit event' do
          expect { service.execute }.not_to change { AuditEventReader.count }
        end
      end

      context 'when nothing changes' do
        let(:params) { { name: 'Original' } }

        it 'does not create an audit event' do
          expect { service.execute }.not_to change { AuditEventReader.count }
        end
      end

      context 'when the application is owned by a group' do
        let_it_be(:group) { create(:group) }

        let_it_be(:user) { create(:user, owner_of: group) }
        let(:application) { create(:oauth_application, :group_owned, owner: group, name: 'Original') }

        it 'records the audit event on the group', :aggregate_failures do
          expect { service.execute }.to change { AuditEventReader.count }.by(1)
          expect(AuditEventReader.last).to have_attributes(entity_type: 'Group', entity_id: group.id)
        end
      end
    end
  end
end
