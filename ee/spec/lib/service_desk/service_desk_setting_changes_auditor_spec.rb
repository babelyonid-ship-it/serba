# frozen_string_literal: true

require 'spec_helper'

RSpec.describe ServiceDesk::ServiceDeskSettingChangesAuditor, :aggregate_failures, feature_category: :service_desk do
  using RSpec::Parameterized::TableSyntax

  describe '#execute' do
    let_it_be(:user) { create(:user) }
    let_it_be(:group) { create(:group) }
    let_it_be(:project) { create(:project, group: group) }
    let_it_be_with_reload(:settings) { create(:service_desk_setting, project: project) }

    subject(:execute) { described_class.new(user, settings, project).execute }

    where(:column, :from_value, :to_value) do
      [
        [:add_external_participants_from_cc, false, true],
        [:add_external_participants_from_cc, true, false],
        [:outgoing_name, 'Old name', 'New name']
      ]
    end

    with_them do
      before do
        stub_licensed_features(extended_audit_events: true, external_audit_events: true)
        create(:audit_events_group_external_streaming_destination, group: group)
        settings.update!(column => from_value)
        settings.update!(column => to_value)
      end

      it 'creates a project audit event with author, from and to' do
        expect { execute }.to change { AuditEventReader.count }.by(1)

        expect(AuditEventReader.last).to have_attributes(
          author_id: user.id,
          entity_id: project.id,
          entity_type: 'Project',
          details: include(
            change: described_class::AUDITED_COLUMNS[column],
            from: from_value,
            to: to_value
          )
        )
      end

      it 'streams the audit event' do
        expect(AuditEvents::AuditEventStreamingWorker).to receive(:perform_async)
          .with("service_desk_#{column}_updated", anything, anything)

        execute
      end
    end

    context 'when outgoing_name changes between blank values' do
      before do
        settings.update!(outgoing_name: nil)
        settings.update!(outgoing_name: '')
      end

      it 'does not create an audit event' do
        expect { execute }.not_to change { AuditEventReader.count }
      end
    end
  end
end
