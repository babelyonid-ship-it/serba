# frozen_string_literal: true

# Requires `record`: a persisted settings row with `ai_audit_events_storage_enabled` set to false.
RSpec.shared_examples 'syncs AI Governance settings with audit event storage' do
  let(:sub_settings) { ::Ai::Governance::SubSettings::SETTINGS }
  let(:lock_columns) { record.attributes.keys.grep(/\Alock_/) }

  before do
    record.update!(
      ai_audit_events_storage_enabled: false,
      ai_governance_enabled: false,
      **sub_settings.index_with(false)
    )
  end

  context 'when storage turns on' do
    it 'turns on AI Governance and the sub-settings' do
      record.update!(ai_audit_events_storage_enabled: true)

      expect(record.reload).to have_attributes(
        ai_governance_enabled: true,
        **sub_settings.index_with(true)
      )
    end

    it 'keeps a sub-setting changed in the same save' do
      record.update!(ai_governance_mcp_auditing_enabled: true)

      record.update!(ai_audit_events_storage_enabled: true, ai_governance_mcp_auditing_enabled: false)

      expect(record.reload).to have_attributes(
        ai_governance_enabled: true,
        ai_governance_dap_dashboard_enabled: true,
        ai_governance_external_agents_dashboard_enabled: true,
        ai_governance_mcp_auditing_enabled: false
      )
    end

    it 'does not change any lock' do
      expect { record.update!(ai_audit_events_storage_enabled: true) }
        .not_to change { record.reload.attributes.slice(*lock_columns) }
    end
  end

  context 'when storage turns off' do
    before do
      record.update!(ai_audit_events_storage_enabled: true)
    end

    it 'turns off the sub-settings and leaves AI Governance unchanged' do
      record.update!(ai_audit_events_storage_enabled: false)

      expect(record.reload).to have_attributes(
        ai_governance_enabled: true,
        **sub_settings.index_with(false)
      )
    end

    it 'does not change any lock' do
      expect { record.update!(ai_audit_events_storage_enabled: false) }
        .not_to change { record.reload.attributes.slice(*lock_columns) }
    end
  end

  context 'when storage does not change' do
    it 'keeps direct edits to the other settings' do
      record.update!(ai_governance_enabled: true, ai_governance_dap_dashboard_enabled: true)

      expect(record.reload).to have_attributes(
        ai_governance_enabled: true,
        ai_governance_dap_dashboard_enabled: true,
        ai_governance_external_agents_dashboard_enabled: false,
        ai_governance_mcp_auditing_enabled: false
      )
    end
  end
end
