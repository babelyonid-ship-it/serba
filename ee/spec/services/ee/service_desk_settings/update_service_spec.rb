# frozen_string_literal: true

require 'spec_helper'

RSpec.describe ServiceDeskSettings::UpdateService, :aggregate_failures, feature_category: :service_desk do
  describe '#execute' do
    let_it_be(:user) { create(:user) }
    let_it_be_with_reload(:settings) do
      create(:service_desk_setting, outgoing_name: 'original name', add_external_participants_from_cc: false)
    end

    let(:project) { settings.project }

    subject(:execute) { described_class.new(project, user, params).execute }

    before do
      stub_licensed_features(extended_audit_events: true)
    end

    context 'when audited settings change' do
      let(:params) { { outgoing_name: 'new name', add_external_participants_from_cc: true } }

      it 'creates an audit event for each changed setting' do
        expect { execute }.to change { AuditEventReader.count }.by(2)

        expect(AuditEventReader.last(2).map { |event| event.details[:change] }).to contain_exactly(
          'outgoing name',
          'add external participants from CC'
        )
      end
    end

    context 'when audit events are not licensed' do
      let(:params) { { outgoing_name: 'new name', add_external_participants_from_cc: true } }

      include_context 'does not create audit event when not licensed'
    end

    context 'when audited settings keep their value' do
      let(:params) { { outgoing_name: 'original name', add_external_participants_from_cc: false } }

      it 'does not create an audit event' do
        expect { execute }.not_to change { AuditEventReader.count }
      end
    end

    context 'when only an unaudited setting changes' do
      let(:params) { { project_key: 'foo' } }

      it 'does not create an audit event' do
        expect { execute }.not_to change { AuditEventReader.count }
      end
    end

    context 'when the update fails' do
      let(:params) { { outgoing_name: 'new name', project_key: 'invalid key!' } }

      it 'does not create an audit event' do
        expect(execute).to be_error
        expect(AuditEventReader.count).to eq(0)
      end
    end
  end
end
