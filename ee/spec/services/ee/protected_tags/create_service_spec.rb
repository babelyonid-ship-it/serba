# frozen_string_literal: true

require 'spec_helper'

RSpec.describe ProtectedTags::CreateService, feature_category: :source_code_management do
  let_it_be_with_reload(:project) { create(:project) }
  let_it_be(:user) { create(:user, maintainer_of: project) }

  let(:params) do
    { name: 'v*', create_access_levels_attributes: [{ access_level: Gitlab::Access::DEVELOPER }] }
  end

  subject(:service) { described_class.new(project, user, params) }

  describe '#execute' do
    before do
      stub_licensed_features(admin_audit_log: true, audit_events: true, extended_audit_events: true)
    end

    it 'audits the new protected tag', :aggregate_failures do
      expect { service.execute }.to change { AuditEventReader.count }.by(1)

      expect(AuditEventReader.last).to have_attributes(
        author_id: user.id,
        project_id: project.id,
        target_id: project.protected_tags.last.id,
        target_type: 'ProtectedTag'
      )
      expect(AuditEventReader.last.details).to include(
        event_name: 'protected_tag_created',
        target_details: 'v*',
        custom_message: 'Added protected tag with [allowed to create: ["Developers + Maintainers"]]',
        create_access_levels: ['Developers + Maintainers']
      )
    end

    context 'when the protected tag is not created' do
      let(:params) { { name: '' } }

      it 'does not audit', :aggregate_failures do
        expect { service.execute }.not_to change { AuditEventReader.count }

        expect(ProtectedTag.count).to eq(0)
      end
    end

    context 'when audit events are not licensed' do
      before do
        stub_licensed_features(admin_audit_log: false, audit_events: false, extended_audit_events: false)
      end

      it 'creates the protected tag without a snapshot or audit', :aggregate_failures do
        expect(Repositories::ProtectedTagAuditor).not_to receive(:snapshot)

        expect { service.execute }
          .to change { project.protected_tags.count }.by(1)
          .and not_change { AuditEventReader.count }
      end
    end
  end
end
