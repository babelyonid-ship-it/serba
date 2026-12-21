# frozen_string_literal: true

require 'spec_helper'

RSpec.describe ProtectedTags::UpdateService, feature_category: :source_code_management do
  let_it_be_with_reload(:project) { create(:project) }
  let_it_be(:user) { create(:user, maintainer_of: project) }
  let_it_be(:member) { create(:user, developer_of: project) }

  let!(:protected_tag) { create(:protected_tag, project: project, name: 'v*') }
  let(:maintainers_id) { protected_tag.create_access_levels.first.id }

  subject(:service) { described_class.new(project, user, params) }

  describe '#execute' do
    before do
      stub_licensed_features(
        admin_audit_log: true, audit_events: true, extended_audit_events: true, protected_refs_for_users: true
      )
    end

    context 'when a role is changed' do
      let(:params) do
        { create_access_levels_attributes: [{ id: maintainers_id, access_level: Gitlab::Access::DEVELOPER }] }
      end

      it 'audits the previous and new access levels', :aggregate_failures do
        expect { service.execute(protected_tag) }.to change { AuditEventReader.count }.by(1)

        expect(AuditEventReader.last).to have_attributes(
          author_id: user.id, project_id: project.id, target_id: protected_tag.id, target_type: 'ProtectedTag'
        )
        expect(AuditEventReader.last.details).to include(
          event_name: 'protected_tag_updated',
          target_details: 'v*',
          custom_message: 'Changed allowed to create from ["Maintainers"] to ["Developers + Maintainers"]',
          change: 'allowed to create',
          from: ['Maintainers'],
          to: ['Developers + Maintainers']
        )
      end
    end

    context 'when a role is replaced by a user' do
      let(:params) do
        { create_access_levels_attributes: [{ id: maintainers_id, _destroy: true }, { user_id: member.id }] }
      end

      it 'audits the previous and new access levels', :aggregate_failures do
        expect { service.execute(protected_tag) }.to change { AuditEventReader.count }.by(1)

        expect(AuditEventReader.last.details).to include(
          change: 'allowed to create',
          from: ['Maintainers'],
          to: [member.name]
        )
      end
    end

    context 'when the name is changed' do
      let(:params) { { name: 'release-*' } }

      it 'audits the previous and new name', :aggregate_failures do
        expect { service.execute(protected_tag) }.to change { AuditEventReader.count }.by(1)

        expect(AuditEventReader.last.details).to include(
          event_name: 'protected_tag_updated',
          target_details: 'release-*',
          custom_message: 'Changed name from v* to release-*',
          change: 'name',
          from: 'v*',
          to: 'release-*'
        )
      end
    end

    context 'when nothing is changed' do
      let(:params) do
        {
          name: 'v*',
          create_access_levels_attributes: [{ id: maintainers_id, access_level: Gitlab::Access::MAINTAINER }]
        }
      end

      it 'does not audit' do
        expect { service.execute(protected_tag) }.not_to change { AuditEventReader.count }
      end
    end

    context 'when the protected tag is not updated' do
      let(:params) { { name: '' } }

      it 'does not audit', :aggregate_failures do
        expect { service.execute(protected_tag) }.not_to change { AuditEventReader.count }

        expect(protected_tag.reload.name).to eq('v*')
      end
    end

    context 'when the user cannot update protected tags' do
      let_it_be(:user) { create(:user) }

      let(:params) { { name: 'release-*' } }

      it 'does not take a snapshot or audit', :aggregate_failures do
        expect(Repositories::ProtectedTagAuditor).not_to receive(:snapshot)

        expect { service.execute(protected_tag) }
          .to raise_error(Gitlab::Access::AccessDeniedError)
          .and not_change { AuditEventReader.count }
      end
    end

    context 'when audit events are not licensed' do
      let(:params) { { name: 'release-*' } }

      before do
        stub_licensed_features(admin_audit_log: false, audit_events: false, extended_audit_events: false)
      end

      it 'updates the protected tag without a snapshot or audit', :aggregate_failures do
        expect(Repositories::ProtectedTagAuditor).not_to receive(:snapshot)

        expect { service.execute(protected_tag) }
          .to change { protected_tag.reload.name }.from('v*').to('release-*')
          .and not_change { AuditEventReader.count }
      end
    end
  end
end
