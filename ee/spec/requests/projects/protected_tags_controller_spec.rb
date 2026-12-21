# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Projects::ProtectedTagsController, feature_category: :source_code_management do
  let_it_be_with_reload(:project) { create(:project) }
  let_it_be(:user) { create(:user, maintainer_of: project) }

  let!(:protected_tag) { create(:protected_tag, project: project, name: 'v*') }

  before do
    stub_licensed_features(admin_audit_log: true, audit_events: true, extended_audit_events: true)
    sign_in(user)
  end

  describe 'PUT #update' do
    let(:params) do
      {
        protected_tag: {
          create_access_levels_attributes: [
            { id: protected_tag.create_access_levels.first.id, access_level: Gitlab::Access::DEVELOPER }
          ]
        }
      }
    end

    it 'audits the change to who is allowed to create the tag', :aggregate_failures do
      expect { put project_protected_tag_path(project, protected_tag), params: params }
        .to change { AuditEventReader.count }.by(1)

      expect(response).to have_gitlab_http_status(:ok)
      expect(AuditEventReader.last).to have_attributes(
        author_id: user.id, project_id: project.id, target_id: protected_tag.id, target_type: 'ProtectedTag'
      )
      expect(AuditEventReader.last.details).to include(
        event_name: 'protected_tag_updated',
        target_details: 'v*',
        change: 'allowed to create',
        from: ['Maintainers'],
        to: ['Developers + Maintainers']
      )
    end
  end
end
