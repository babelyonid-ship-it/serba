# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Admin::GroupsController, :enable_admin_mode, :with_current_organization,
  feature_category: :groups_and_projects do
  let_it_be_with_reload(:group) { create(:group, :allow_runner_registration_token) }
  let_it_be(:project) { create(:project, namespace: group) }
  let_it_be(:admin) { create(:admin) }

  before do
    sign_in(admin)
  end

  describe 'GET /admin/groups' do
    it 'renders the groups list page', :aggregate_failures do
      get admin_groups_path

      expect(response).to have_gitlab_http_status(:ok)
      expect(response.body).to have_css('#js-admin-groups-app')
    end
  end

  describe 'DELETE /admin/groups/:id' do
    it 'schedules a group destroy' do
      Sidekiq::Testing.fake! do
        expect { delete admin_group_path(project.group) }.to change { GroupDestroyWorker.jobs.size }.by(1)
      end
    end

    it 'redirects to the admin groups path', :aggregate_failures do
      delete admin_group_path(project.group)

      expect(flash[:toast]).to eq(format(_("Group '%{group_name}' is being deleted."), group_name: group.full_name))
      expect(response).to redirect_to(admin_groups_path)
    end
  end

  describe 'POST /admin/groups' do
    it 'creates group' do
      expect do
        post admin_groups_path, params: { group: { path: 'test', name: 'test' } }
      end.to change { Group.count }.by(1)
    end

    it 'creates namespace_settings for group' do
      expect do
        post admin_groups_path, params: { group: { path: 'test', name: 'test' } }
      end.to change { NamespaceSetting.count }.by(1)
    end

    it 'creates admin_note for group' do
      expect do
        post admin_groups_path, params: {
          group: { path: 'test', name: 'test', admin_note_attributes: { note: 'test' } }
        }
      end.to change { Namespace::AdminNote.count }.by(1)
    end

    it 'delegates to Groups::CreateService service instance' do
      expect_next_instance_of(::Groups::CreateService) do |service|
        expect(service).to receive(:execute).once.and_call_original
      end

      post admin_groups_path, params: { group: { path: 'test', name: 'test' } }
    end

    context 'when organization_id is not in params' do
      it 'assigns Current.organization to newly created group' do
        post admin_groups_path, params: { group: { path: 'test', name: 'test' } }

        expect(Group.last.organization_id).to eq(current_organization.id)
      end
    end

    context 'when organization_id is set' do
      let_it_be(:organization) { create(:organization) }

      it 'assigns specified organization to newly created group' do
        post admin_groups_path, params: { group: { organization_id: organization.id, path: 'test', name: 'test' } }

        expect(Group.last.organization_id).to eq(organization.id)
      end
    end
  end

  describe 'PUT /admin/groups/:id' do
    let(:allow_runner_registration_token) { false }

    subject(:update!) do
      put admin_group_path(group), params: { group: { runner_registration_enabled: new_value } }
    end

    before do
      stub_application_setting(allow_runner_registration_token: allow_runner_registration_token)
      group.update!(runner_registration_enabled: runner_registration_enabled)
    end

    context 'when enabling runner registration' do
      let(:runner_registration_enabled) { false }
      let(:new_value) { '1' }

      it 'updates the setting successfully', :aggregate_failures do
        update!

        expect(response).to have_gitlab_http_status(:found)
        expect(group.reload.runner_registration_enabled).to be(true)
      end

      it 'does not change the registration token' do
        expect do
          update!
          group.reload
        end.not_to change { group.runners_token }
      end
    end

    context 'when disabling runner registration' do
      let(:runner_registration_enabled) { true }
      let(:new_value) { '0' }

      it 'does not change the registration token' do
        expect do
          update!
          group.reload
        end.not_to change { group.runners_token }
      end

      context 'with registration tokens enabled' do
        let(:allow_runner_registration_token) { true }

        it 'updates the setting successfully', :aggregate_failures do
          update!

          expect(response).to have_gitlab_http_status(:found)
          expect(group.reload.runner_registration_enabled).to be(false)
        end

        it 'changes the registration token' do
          expect do
            update!
            group.reload
          end.to change { group.runners_token }
        end
      end
    end
  end
end
