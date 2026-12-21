# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Authn::OauthApplications::AuditUpdateService, feature_category: :system_access do
  let_it_be(:user) { create(:user) }
  let_it_be(:group) { create(:group, owners: user) }
  let_it_be_with_refind(:application) { create(:oauth_application, :group_owned, owner: group, name: 'Original') }

  before do
    stub_licensed_features(extended_audit_events: true)
  end

  it 'records the event on the group', :aggregate_failures do
    service = described_class.new(application, current_user: user)
    application.update!(name: 'Renamed')

    expect { service.execute }.to change { AuditEventReader.count }.by(1)

    event = AuditEventReader.last
    expect(event).to have_attributes(entity_type: 'Group', entity_id: group.id, author_id: user.id)
    expect(event.details).to include(
      event_name: 'oauth_application_updated',
      custom_message: 'OAuth application updated',
      changes: { name: { from: 'Original', to: 'Renamed' } }
    )
  end
end
