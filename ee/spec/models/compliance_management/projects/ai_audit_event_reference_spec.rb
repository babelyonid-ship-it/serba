# frozen_string_literal: true

require 'spec_helper'

RSpec.describe ComplianceManagement::Projects::AiAuditEventReference, feature_category: :compliance_management do
  let_it_be(:violation) { create(:project_compliance_violation, :ai_audit_event) }

  subject(:reference) { described_class.new(violation) }

  it 'identifies the AI audit event by its UUID' do
    expect(reference.to_global_id.to_s)
      .to eq("gid://gitlab/AuditEvents::AiAuditEvent/#{violation.audit_event_cloud_id}")
  end

  it 'returns what the violation recorded about the event', :aggregate_failures do
    expect(reference).to have_attributes(
      created_at: violation.audit_event_created_at,
      target_id: violation.workflow_id,
      target_type: 'Ai::DuoWorkflows::Workflow',
      target_details: "Agent session #{violation.workflow_id}",
      entity_id: violation.project_id,
      entity_type: 'Project',
      entity_path: violation.project.full_path,
      project: violation.project
    )
  end

  it 'returns nothing it does not record', :aggregate_failures do
    expect(reference).to have_attributes(author: nil, user: nil, event_name: nil, details: nil, ip_address: nil)
  end

  context 'for a violation raised from an AI governance session' do
    let_it_be(:violation) { create(:project_compliance_violation, :ai_governance_session_audit_event) }

    it 'targets the session', :aggregate_failures do
      expect(reference).to have_attributes(
        target_id: violation.ai_governance_session_id,
        target_type: 'Ai::Governance::Session',
        target_details: 'External agent session'
      )
    end
  end
end
