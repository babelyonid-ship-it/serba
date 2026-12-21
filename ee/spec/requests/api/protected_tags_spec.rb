# frozen_string_literal: true

require 'spec_helper'

RSpec.describe API::ProtectedTags, feature_category: :source_code_management do
  let_it_be_with_reload(:project) { create(:project, :repository) }
  let_it_be(:user) { create(:user, maintainer_of: project) }

  let(:invited_group) { create(:project_group_link, project: project).group }
  let(:project_member) { create(:project_member, project: project).user }
  let(:protected_name) { 'feature' }
  let(:tag_name) { protected_name }

  let!(:protected_tag) do
    create(:protected_tag, project: project, name: protected_name)
  end

  describe "GET /projects/:id/protected_tags" do
    let(:route) { "/projects/#{project.id}/protected_tags" }

    it 'returns user and group ids for the access levels' do
      protected_tag.create_access_levels.create!(user: project_member)

      get api(route, user)

      expect(response).to have_gitlab_http_status(:ok)

      user_ids = json_response.last['create_access_levels'].pluck('user_id')
      expect(user_ids).to match_array([nil, project_member.id])
    end
  end

  describe "GET /projects/:id/protected_tags/:tag" do
    let(:route) { "/projects/#{project.id}/protected_tags/#{tag_name}" }

    it 'returns user and group ids for the access levels' do
      protected_tag.create_access_levels.create!(group: invited_group)

      get api(route, user)

      group_ids = json_response['create_access_levels'].pluck('group_id')
      expect(group_ids).to match_array([nil, invited_group.id])
    end

    it 'does not expose member_role_id or member_role_name in access levels', :aggregate_failures do
      get api(route, user)

      json_response['create_access_levels'].each do |level|
        expect(level).not_to have_key('member_role_id')
        expect(level).not_to have_key('member_role_name')
      end
    end
  end

  describe 'create access level visibility #security' do
    using RSpec::Parameterized::TableSyntax

    let_it_be_with_reload(:project) { create(:project, :public, :repository) }
    let_it_be(:private_group) { create(:group, :private) }
    let_it_be(:maintainer) { create(:user, maintainer_of: project) }
    let_it_be(:maintainer_in_group) { create(:user, maintainer_of: project, guest_of: private_group) }
    let_it_be(:non_member) { create(:user) }

    let(:current_caller) { public_send(caller_name) }
    let(:levels) { json_response.fetch('create_access_levels') }
    let(:group_level) { protected_tag.create_access_levels.create!(group: private_group) }

    before do
      stub_licensed_features(protected_refs_for_users: true)
      create(:project_group_link, project: project, group: private_group, group_access: Gitlab::Access::DEVELOPER)
      group_level
    end

    shared_examples 'create access levels by caller' do
      it 'is forbidden for a non-member' do
        get api(route, non_member)

        expect(response).to have_gitlab_http_status(:forbidden)
      end

      where(:caller_name, :group_visible) do
        :maintainer          | false
        :maintainer_in_group | true
      end

      with_them do
        it 'shows the private group only to a caller who can read it', :aggregate_failures do
          get api(route, current_caller)

          expected = if group_visible
                       { 'group_id' => private_group.id, 'access_level_description' => private_group.name }
                     else
                       { 'group_id' => nil, 'access_level_description' => 'Group' }
                     end

          expect(response).to have_gitlab_http_status(:ok)
          expect(levels).to include(a_hash_including({ 'id' => group_level.id }.merge(expected)))
          expect(response.body).not_to include(private_group.name) unless group_visible
        end

        it 'does not change a role access level', :aggregate_failures do
          get api(route, current_caller)

          expect(levels).to include(
            a_hash_including(
              'access_level' => Gitlab::Access::MAINTAINER,
              'group_id' => nil,
              'access_level_description' => 'Maintainers'
            )
          )
        end
      end
    end

    context 'when listing protected tags' do
      let(:route) { "/projects/#{project.id}/protected_tags" }
      let(:levels) { json_response.find { |entry| entry['name'] == protected_tag.name }.fetch('create_access_levels') }

      it_behaves_like 'create access levels by caller'
    end

    context 'when retrieving a protected tag' do
      let(:route) { "/projects/#{project.id}/protected_tags/#{protected_tag.name}" }

      it_behaves_like 'create access levels by caller'
    end
  end

  describe 'POST /projects/:id/protected_tags' do
    let(:tag_name) { 'new_tag' }
    let(:post_endpoint) { api("/projects/#{project.id}/protected_tags", user) }

    def expect_protection_to_be_successful
      expect(response).to have_gitlab_http_status(:created)
      expect(json_response['name']).to eq(tag_name)
    end

    context 'when audit events are licensed' do
      before do
        stub_licensed_features(admin_audit_log: true, audit_events: true, extended_audit_events: true)
      end

      it 'audits the new protected tag', :aggregate_failures do
        expect { post post_endpoint, params: { name: tag_name } }.to change { AuditEventReader.count }.by(1)

        expect_protection_to_be_successful
        expect(AuditEventReader.last).to have_attributes(author_id: user.id, project_id: project.id)
        expect(AuditEventReader.last.details).to include(
          event_name: 'protected_tag_created',
          target_details: tag_name,
          create_access_levels: ['Maintainers']
        )
      end
    end

    context 'with granular access' do
      it 'can protect a tag while allowing an individual user to create tags' do
        post post_endpoint, params: { name: tag_name, allowed_to_create: [{ user_id: project_member.id }] }

        expect_protection_to_be_successful
        expect(json_response['create_access_levels'][0]['user_id']).to eq(project_member.id)
      end

      it 'can protect a tag while allowing a group to create tags' do
        post post_endpoint, params: { name: tag_name, allowed_to_create: [{ group_id: invited_group.id }] }

        expect_protection_to_be_successful
        expect(json_response['create_access_levels'][0]['group_id']).to eq(invited_group.id)
      end

      it 'avoids creating default access levels unless necessary' do
        post post_endpoint, params: { name: tag_name, allowed_to_create: [{ user_id: project_member.id }] }

        expect(response).to have_gitlab_http_status(:created)
        expect(json_response['create_access_levels'].count).to eq(1)
        expect(json_response['create_access_levels'][0]['user_id']).to eq(project_member.id)
        expect(json_response['create_access_levels'][0]['access_level']).to eq(Gitlab::Access::MAINTAINER)
      end

      context 'when allowed_to_create format is incorrect' do
        it 'returns a bad request error' do
          post post_endpoint, params: { name: tag_name, allowed_to_create: [''] }

          expect(response).to have_gitlab_http_status(:bad_request)
          expect(json_response['error']).to eq('allowed_to_create is invalid')
        end
      end

      context 'when valid deploy key is passed' do
        let(:deploy_key) { create(:deploy_key, write_access_to: project, user: user) }

        it 'can protect a tag while allowing a deploy key to create tags' do
          post post_endpoint, params: { name: tag_name, allowed_to_create: [{ deploy_key_id: deploy_key.id }] }

          expect_protection_to_be_successful
          expect(json_response['create_access_levels'][0]['deploy_key_id']).to eq(deploy_key.id)
        end
      end

      context 'when an invalid deploy key is passed' do
        let(:deploy_key) { create(:deploy_key) }

        it 'cannot protect a tag' do
          post post_endpoint, params: { name: tag_name, allowed_to_create: [{ deploy_key_id: deploy_key.id }] }

          expect(response).to have_gitlab_http_status(:unprocessable_entity)
        end
      end

      context 'when protected_refs_for_users feature is not available' do
        before do
          stub_licensed_features(protected_refs_for_users: false)
        end

        it 'cannot protect a tag for a user or group only' do
          allowed_to_create_param = [{ group_id: invited_group.id, user_id: project_member.id }]
          post post_endpoint, params: { name: tag_name, allowed_to_create: allowed_to_create_param }

          expect(response).to have_gitlab_http_status(:unprocessable_entity)
        end
      end
    end
  end

  describe 'DELETE /projects/:id/protected_tags/:tag' do
    before do
      stub_licensed_features(admin_audit_log: true, audit_events: true, extended_audit_events: true)
    end

    it 'audits the removal of the protected tag', :aggregate_failures do
      expect { delete api("/projects/#{project.id}/protected_tags/#{tag_name}", user) }
        .to change { AuditEventReader.count }.by(1)

      expect(response).to have_gitlab_http_status(:no_content)
      expect(AuditEventReader.last).to have_attributes(author_id: user.id, project_id: project.id)
      expect(AuditEventReader.last.details).to include(
        event_name: 'protected_tag_removed',
        target_details: protected_name,
        create_access_levels: ['Maintainers']
      )
    end
  end
end
