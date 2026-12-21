# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Admin::IdentitiesController, :enable_admin_mode, feature_category: :system_access do
  let(:admin) { create(:admin) }

  before do
    sign_in(admin)
  end

  describe 'GET /admin/users/:user_id/identities' do
    context 'when the user has no identities' do
      it 'shows no identities' do
        get admin_user_identities_path(admin)

        expect(response).to have_gitlab_http_status(:ok)
        expect(response.body).to include('This user has no identities')
      end
    end

    context 'when the user has identities' do
      let(:ldap_user) { create(:omniauth_user, provider: 'ldapmain', extern_uid: 'ldap-uid') }

      it 'shows identities' do
        get admin_user_identities_path(ldap_user)

        expect(response).to have_gitlab_http_status(:ok)
        expect(response.body).to include('ldap-uid')
        expect(response.body).not_to include('This user has no identities')
      end
    end
  end

  describe 'POST /admin/users/:user_id/identities' do
    let!(:user) { create(:user) }
    let(:params) { { identity: { provider: 'github', extern_uid: '12345' } } }

    context 'when another cell holds the claim for the identity' do
      include_context 'with claiming tools'

      before do
        allow(claim_service).to receive(:begin_update).and_raise(GRPC::AlreadyExists)
      end

      it 'creates no identity' do
        expect { post admin_user_identities_path(user), params: params }.not_to change { Identity.count }
      end

      it 'shows the form again with the "already taken" message' do
        post admin_user_identities_path(user), params: params

        expect(response).to have_gitlab_http_status(:ok)
        expect(response.body).to include("Extern uid #{Identity::EXTERN_UID_TAKEN_MESSAGE}")
      end
    end
  end

  describe 'PUT /admin/users/:user_id/identities/:id' do
    let(:user) { create(:omniauth_user, provider: 'ldapmain', extern_uid: 'uid=myuser,ou=people,dc=example,dc=com') }

    it 'repairs ldap blocks' do
      expect_next_instance_of(::Users::RepairLdapBlockedService) do |instance|
        expect(instance).to receive(:execute)
      end

      put admin_user_identity_path(user, user.ldap_identity), params: { identity: { provider: 'twitter' } }
    end

    context 'when another cell holds the claim for the new extern_uid' do
      let!(:identity) { create(:identity, provider: 'github', extern_uid: '12345') }
      let(:params) { { identity: { extern_uid: '67890' } } }

      include_context 'with claiming tools'

      before do
        allow(claim_service).to receive(:begin_update).and_raise(GRPC::AlreadyExists)
      end

      it 'keeps the extern_uid of the identity' do
        put admin_user_identity_path(identity.user, identity), params: params

        expect(identity.reload.extern_uid).to eq('12345')
      end

      it 'shows the form again with the "already taken" message' do
        put admin_user_identity_path(identity.user, identity), params: params

        expect(response).to have_gitlab_http_status(:ok)
        expect(response.body).to include("Extern uid #{Identity::EXTERN_UID_TAKEN_MESSAGE}")
      end
    end
  end

  describe 'DELETE /admin/users/:user_id/identities/:id' do
    let(:user) { create(:omniauth_user, provider: 'ldapmain', extern_uid: 'uid=myuser,ou=people,dc=example,dc=com') }

    it 'repairs ldap blocks' do
      expect_next_instance_of(::Users::RepairLdapBlockedService) do |instance|
        expect(instance).to receive(:execute)
      end

      delete admin_user_identity_path(user, user.ldap_identity)
    end
  end
end
