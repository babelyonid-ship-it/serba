# frozen_string_literal: true

require 'spec_helper'
require_migration!

RSpec.describe DeleteAbuseEventsWithoutAbuseReport, migration: :gitlab_main_org, feature_category: :insider_threat do
  let(:organization) { table(:organizations).create!(name: 'organization', path: 'organization') }
  let(:user) do
    table(:users).create!(email: 'user@example.com', username: 'user', organization_id: organization.id,
      projects_limit: 10)
  end

  let(:abuse_report) do
    table(:abuse_reports).create!(reporter_id: user.id, user_id: user.id, organization_id: organization.id)
  end

  let(:abuse_events) { table(:abuse_events) }

  let!(:event_with_report) { create_event(abuse_report_id: abuse_report.id) }
  let!(:event_without_report) { create_event(abuse_report_id: nil) }

  it 'deletes only the events without an abuse report' do
    migrate!

    expect(abuse_events.pluck(:id)).to contain_exactly(event_with_report.id)
  end

  def create_event(abuse_report_id:)
    abuse_events.create!(user_id: user.id, abuse_report_id: abuse_report_id, source: 0,
      organization_id: organization.id)
  end
end
