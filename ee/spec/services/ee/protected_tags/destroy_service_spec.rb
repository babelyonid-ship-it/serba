# frozen_string_literal: true

require 'spec_helper'

RSpec.describe ProtectedTags::DestroyService, feature_category: :source_code_management do
  let_it_be_with_reload(:project) { create(:project) }
  let_it_be(:user) { create(:user, maintainer_of: project) }

  let!(:protected_tag) { create(:protected_tag, project: project, name: 'v*') }

  subject(:service) { described_class.new(project, user) }

  describe '#execute' do
    before do
      stub_licensed_features(admin_audit_log: true, audit_events: true, extended_audit_events: true)
    end

    it 'audits the removal with who was allowed to create the tag', :aggregate_failures do
      expect { service.execute(protected_tag) }.to change { AuditEventReader.count }.by(1)

      expect(AuditEventReader.last).to have_attributes(
        author_id: user.id, project_id: project.id, target_id: protected_tag.id, target_type: 'ProtectedTag'
      )
      expect(AuditEventReader.last.details).to include(
        event_name: 'protected_tag_removed',
        target_details: 'v*',
        custom_message: 'Unprotected tag',
        create_access_levels: ['Maintainers']
      )
    end

    context 'when the protected tag is not removed' do
      before do
        allow(protected_tag).to receive(:destroy).and_return(false)
      end

      it 'does not audit' do
        expect { service.execute(protected_tag) }.not_to change { AuditEventReader.count }
      end
    end

    context 'when the user cannot remove protected tags' do
      let_it_be(:user) { create(:user) }

      it 'does not take a snapshot or audit', :aggregate_failures do
        expect(Repositories::ProtectedTagAuditor).not_to receive(:snapshot)

        expect { service.execute(protected_tag) }
          .to raise_error(Gitlab::Access::AccessDeniedError)
          .and not_change { AuditEventReader.count }
      end
    end

    context 'when audit events are not licensed' do
      before do
        stub_licensed_features(admin_audit_log: false, audit_events: false, extended_audit_events: false)
      end

      it 'removes the protected tag without a snapshot or audit', :aggregate_failures do
        expect(Repositories::ProtectedTagAuditor).not_to receive(:snapshot)

        expect { service.execute(protected_tag) }
          .to change { project.protected_tags.count }.by(-1)
          .and not_change { AuditEventReader.count }
      end
    end
  end
end
