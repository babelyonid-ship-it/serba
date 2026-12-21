# frozen_string_literal: true

require 'spec_helper'

RSpec.describe API::GroupApplications, :aggregate_failures, feature_category: :system_access do
  let_it_be(:group) { create(:group, :private) }
  let_it_be(:owner) { create(:user, owner_of: group) }
  let_it_be(:maintainer) { create(:user, maintainer_of: group) }
  let_it_be(:developer) { create(:user, developer_of: group) }
  let_it_be(:guest) { create(:user, guest_of: group) }
  let_it_be(:non_member) { create(:user) }

  let_it_be(:other_group) { create(:group, :private) }
  let_it_be(:other_group_application) { create(:oauth_application, :group_owned, owner: other_group) }
  let_it_be(:user_owned_application) { create(:oauth_application, owner: owner) }

  let_it_be_with_reload(:application) { create(:oauth_application, :group_owned, owner: group) }

  let_it_be(:public_group) { create(:group, :public) }
  let_it_be(:public_group_application) { create(:oauth_application, :group_owned, owner: public_group) }

  let_it_be(:subgroup) { create(:group, :private, parent: group) }
  let_it_be(:project) { create(:project, group: subgroup) }

  let_it_be_with_reload(:granular_application) do
    create(:oauth_application, :granular, owner: group, owner_type: 'Namespace', scopes: 'api',
      boundary: Authz::Boundary.for(subgroup), permissions: :read_member_role)
  end

  def declared_set(app)
    app.reload.granular_scopes.map { |scope| [scope.access, scope.namespace_id, scope.permissions] }
  end

  describe 'GET /groups/:id/applications' do
    it_behaves_like 'authorizing granular token permissions', :read_oauth_application do
      let(:user) { owner }
      let(:boundary_object) { group }
      let(:request) { get api("/groups/#{group.id}/applications", personal_access_token: pat) }
    end

    it 'returns the group applications for an owner' do
      get api("/groups/#{group.id}/applications", owner)

      expect(response).to have_gitlab_http_status(:ok)
      expect(json_response.map { |app| app['id'] }).to contain_exactly(application.id, granular_application.id)
    end

    it 'returns the declared set of each application' do
      get api("/groups/#{group.id}/applications", owner)

      expect(response).to have_gitlab_http_status(:ok)
      expect(json_response.find { |app| app['id'] == application.id }['granular_scopes']).to eq([])
      expect(json_response.find { |app| app['id'] == granular_application.id }['granular_scopes']).to contain_exactly(
        a_hash_including('access' => 'selected_memberships', 'permissions' => ['read_member_role'],
          'group_id' => subgroup.id, 'project_id' => nil)
      )
    end

    it_behaves_like 'a REST list endpoint without N+1 queries' do
      let(:api_request) { -> { get api("/groups/#{group.id}/applications", owner) } }
      let(:add_record) do
        -> do
          create(:oauth_application, :granular, owner: group, owner_type: 'Namespace', scopes: 'api',
            boundary: Authz::Boundary.for(create(:project, group: create(:group, :private, parent: group))),
            permissions: :read_member_role)
        end
      end
    end

    context 'when the granular_oauth_tokens feature flag is disabled' do
      before do
        stub_feature_flags(granular_oauth_tokens: false)
      end

      it 'does not return the declared sets' do
        get api("/groups/#{group.id}/applications", owner)

        expect(response).to have_gitlab_http_status(:ok)
        expect(json_response).to all(exclude('granular_scopes'))
      end
    end

    it 'returns 403 for a maintainer' do
      get api("/groups/#{group.id}/applications", maintainer)

      expect(response).to have_gitlab_http_status(:forbidden)
    end

    it 'returns 403 for a developer' do
      get api("/groups/#{group.id}/applications", developer)

      expect(response).to have_gitlab_http_status(:forbidden)
    end

    it 'returns 403 for a guest' do
      get api("/groups/#{group.id}/applications", guest)

      expect(response).to have_gitlab_http_status(:forbidden)
    end

    it 'returns 404 for a non-member on a private group' do
      get api("/groups/#{group.id}/applications", non_member)

      expect(response).to have_gitlab_http_status(:not_found)
    end

    it 'returns 401 for an unauthenticated user' do
      get api("/groups/#{group.id}/applications")

      expect(response).to have_gitlab_http_status(:unauthorized)
    end
  end

  describe 'GET /groups/:id/applications/:application_id' do
    it_behaves_like 'authorizing granular token permissions', :read_oauth_application do
      let(:user) { owner }
      let(:boundary_object) { group }
      let(:request) do
        get api("/groups/#{group.id}/applications/#{application.id}", personal_access_token: pat)
      end
    end

    it 'returns the application for an owner' do
      get api("/groups/#{group.id}/applications/#{application.id}", owner)

      expect(response).to have_gitlab_http_status(:ok)
      expect(json_response['id']).to eq(application.id)
      expect(json_response['application_name']).to eq(application.name)
      expect(json_response).not_to have_key('secret')
      expect(json_response['granular_scopes']).to eq([])
    end

    it 'returns the declared set of a granular application' do
      get api("/groups/#{group.id}/applications/#{granular_application.id}", owner)

      expect(response).to have_gitlab_http_status(:ok)
      expect(json_response['scopes']).to contain_exactly('api', 'granular')
      expect(json_response['granular_scopes']).to contain_exactly(
        a_hash_including('access' => 'selected_memberships', 'permissions' => ['read_member_role'],
          'group_id' => subgroup.id, 'project_id' => nil)
      )
    end

    it 'does not return the declared set when the granular_oauth_tokens feature flag is disabled' do
      stub_feature_flags(granular_oauth_tokens: false)

      get api("/groups/#{group.id}/applications/#{granular_application.id}", owner)

      expect(response).to have_gitlab_http_status(:ok)
      expect(json_response).not_to have_key('granular_scopes')
    end

    it 'returns 404 for an application owned by another group' do
      get api("/groups/#{group.id}/applications/#{other_group_application.id}", owner)

      expect(response).to have_gitlab_http_status(:not_found)
    end

    it 'returns 404 for a user-owned application' do
      get api("/groups/#{group.id}/applications/#{user_owned_application.id}", owner)

      expect(response).to have_gitlab_http_status(:not_found)
    end

    it 'returns 404 for a non-member on a private group' do
      get api("/groups/#{group.id}/applications/#{application.id}", non_member)

      expect(response).to have_gitlab_http_status(:not_found)
    end

    it 'returns 403 for a maintainer' do
      get api("/groups/#{group.id}/applications/#{application.id}", maintainer)

      expect(response).to have_gitlab_http_status(:forbidden)
    end

    it 'returns 403 for a non-member on a public group without revealing which applications it owns' do
      [public_group_application, other_group_application].each do |app|
        get api("/groups/#{public_group.id}/applications/#{app.id}", non_member)

        expect(response).to have_gitlab_http_status(:forbidden)
      end
    end

    it 'returns 401 for an unauthenticated user' do
      get api("/groups/#{group.id}/applications/#{application.id}")

      expect(response).to have_gitlab_http_status(:unauthorized)
    end
  end

  describe 'POST /groups/:id/applications' do
    let(:create_params) do
      {
        name: 'test_app',
        redirect_uri: 'https://example.com/callback',
        scopes: 'api',
        confidential: false
      }
    end

    it_behaves_like 'authorizing granular token permissions', :create_oauth_application,
      expected_success_status: :created do
      let(:user) { owner }
      let(:boundary_object) { group }
      let(:request) do
        post api("/groups/#{group.id}/applications", personal_access_token: pat), params: create_params
      end
    end

    it 'creates a new application owned by the group' do
      expect do
        post api("/groups/#{group.id}/applications", owner), params: create_params
      end.to change { Authn::OauthApplication.count }.by(1)

      expect(response).to have_gitlab_http_status(:created)
      expect(json_response['application_name']).to eq('test_app')
      expect(json_response['callback_url']).to eq('https://example.com/callback')
      expect(json_response['confidential']).to be(false)
      expect(json_response['secret']).to be_present # the secret is only returned on creation
      expect(json_response['application_id']).to be_present

      app = Authn::OauthApplication.last
      expect(app.owner).to eq(group)
      expect(app.organization).to eq(group.organization)
    end

    it 'returns validation errors' do
      post api("/groups/#{group.id}/applications", owner), params: create_params.merge(redirect_uri: 'invalid url')

      expect(response).to have_gitlab_http_status(:bad_request)
      expect(json_response['message']['redirect_uri']).to be_present
    end

    context 'with granular_scopes' do
      let(:granular_scopes) do
        [
          { access: 'user', permissions: ['execute_mcp_tool'] },
          { access: 'selected_memberships', permissions: ['read_member_role'],
            group_ids: [subgroup.id], project_ids: [project.id] }
        ]
      end

      let(:params) { create_params.merge(granular_scopes: granular_scopes) }
      let(:calling_user) { owner }

      subject(:create_application) do
        post api("/groups/#{group.id}/applications", calling_user), params: params, as: :json
      end

      shared_examples 'rejects the declaration' do |status, message|
        it "returns #{status} and creates nothing" do
          expect { create_application }
            .to not_change { Authn::OauthApplication.count }
            .and not_change { Authz::GranularScope.count }

          expect(response).to have_gitlab_http_status(status)
          expect(json_response['message']).to eq(message)
        end
      end

      it 'creates the application and declares its granular scopes' do
        allow(::Gitlab::Audit::Auditor).to receive(:audit).and_call_original
        expect(::Gitlab::Audit::Auditor).to receive(:audit)
          .with(hash_including(name: 'oauth_application_granular_scopes_updated', scope: group))
          .and_call_original

        expect { create_application }
          .to change { Authn::OauthApplication.count }.by(1)
          .and change { Authz::GranularScope.count }.by(3)

        expect(response).to have_gitlab_http_status(:created)
        expect(json_response).not_to have_key('warnings')
        expect(json_response['secret']).to be_present
        expect(json_response['scopes']).to contain_exactly('api', 'granular')
        expect(json_response['granular_scopes']).to contain_exactly(
          a_hash_including('access' => 'user', 'permissions' => ['execute_mcp_tool'],
            'group_id' => nil, 'project_id' => nil),
          a_hash_including('access' => 'selected_memberships', 'permissions' => ['read_member_role'],
            'group_id' => subgroup.id, 'project_id' => nil),
          a_hash_including('access' => 'selected_memberships', 'permissions' => ['read_member_role'],
            'group_id' => nil, 'project_id' => project.id)
        )

        application = Authn::OauthApplication.find(json_response['id'])
        expect(application.owner).to eq(group)
        expect(application.granular_scopes.map(&:namespace_id))
          .to contain_exactly(nil, subgroup.id, project.project_namespace_id)
      end

      context 'when no user-level scope grants execute_mcp_tool' do
        let(:granular_scopes) do
          [{ access: 'selected_memberships', permissions: ['read_member_role'], group_ids: [subgroup.id] }]
        end

        it 'creates the application with a warning' do
          create_application

          expect(response).to have_gitlab_http_status(:created)
          expect(json_response['warnings']).to contain_exactly(
            'Tokens cannot use the MCP server without a user-level scope granting execute_mcp_tool.'
          )
        end
      end

      context 'when granular_scopes is an empty array' do
        let(:granular_scopes) { [] }

        it 'creates the application without granular scopes' do
          create_application

          expect(response).to have_gitlab_http_status(:created)
          expect(json_response['granular_scopes']).to eq([])
          expect(json_response['scopes']).to eq(['api'])
        end
      end

      context 'with a group outside the owning group' do
        let(:granular_scopes) do
          [{ access: 'selected_memberships', permissions: ['read_member_role'], group_ids: [other_group.id] }]
        end

        it_behaves_like 'rejects the declaration', :not_found,
          'A selected group or project cannot be a boundary for this application.'
      end

      context 'with an access level a group application cannot declare' do
        let(:granular_scopes) { [{ access: 'instance', permissions: ['read_member_role'] }] }

        it_behaves_like 'rejects the declaration', :bad_request,
          'One or more access levels are not allowed for this type of application.'
      end

      context 'when the granular_oauth_tokens feature flag is disabled' do
        before do
          stub_feature_flags(granular_oauth_tokens: false)
        end

        it_behaves_like 'rejects the declaration', :not_found, 'Fine-grained OAuth tokens are disabled.'
      end

      context 'when authenticating with a granular token' do
        let_it_be(:calling_token) do
          create(:granular_pat, user: owner, boundary: ::Authz::Boundary.for(group),
            permissions: [:create_oauth_application])
        end

        subject(:create_application) do
          post api("/groups/#{group.id}/applications", personal_access_token: calling_token), params: params,
            as: :json
        end

        context 'when the requested scopes exceed the token' do
          it_behaves_like 'rejects the declaration', :forbidden,
            'A granular token can only create tokens with equal or lesser permissions.'
        end

        context 'when the requested scopes fit within the token' do
          let(:granular_scopes) do
            [{ access: 'selected_memberships', permissions: ['create_oauth_application'], group_ids: [subgroup.id] }]
          end

          it 'creates the application' do
            expect { create_application }.to change { Authn::OauthApplication.count }.by(1)

            expect(response).to have_gitlab_http_status(:created)
            expect(json_response['granular_scopes']).to contain_exactly(
              a_hash_including('access' => 'selected_memberships', 'permissions' => ['create_oauth_application'],
                'group_id' => subgroup.id)
            )
          end
        end
      end
    end

    it 'returns 403 for a maintainer' do
      post api("/groups/#{group.id}/applications", maintainer), params: create_params

      expect(response).to have_gitlab_http_status(:forbidden)
    end

    it 'returns 404 for a non-member on a private group' do
      post api("/groups/#{group.id}/applications", non_member), params: create_params

      expect(response).to have_gitlab_http_status(:not_found)
    end

    it 'returns 401 for an unauthenticated user' do
      expect do
        post api("/groups/#{group.id}/applications"), params: create_params
      end.not_to change { Authn::OauthApplication.count }

      expect(response).to have_gitlab_http_status(:unauthorized)
    end
  end

  describe 'PUT /groups/:id/applications/:application_id' do
    it_behaves_like 'authorizing granular token permissions', :update_oauth_application do
      let(:user) { owner }
      let(:boundary_object) { group }
      let(:request) do
        put api("/groups/#{group.id}/applications/#{application.id}", personal_access_token: pat), params: {
          name: 'updated_app'
        }
      end
    end

    it 'updates the application for an owner' do
      put api("/groups/#{group.id}/applications/#{application.id}", owner), params: {
        name: 'updated_app'
      }

      expect(response).to have_gitlab_http_status(:ok)
      expect(json_response['application_name']).to eq('updated_app')

      expect(application.reload.name).to eq('updated_app')
    end

    it 'does not update the redirect URI or confidential flag' do
      original_redirect_uri = application.redirect_uri

      put api("/groups/#{group.id}/applications/#{application.id}", owner), params: {
        name: 'updated_app',
        redirect_uri: 'https://attacker.example.com/callback',
        confidential: false
      }

      expect(response).to have_gitlab_http_status(:ok)

      expect(application.reload.redirect_uri).to eq(original_redirect_uri)
      expect(application.confidential).to be(true)
    end

    it 'returns validation errors on invalid update' do
      put api("/groups/#{group.id}/applications/#{application.id}", owner), params: {
        name: ''
      }

      expect(response).to have_gitlab_http_status(:bad_request)
      expect(json_response['message']['name']).to be_present
    end

    it 'keeps the declared set when granular_scopes is not sent' do
      put api("/groups/#{group.id}/applications/#{granular_application.id}", owner), params: { name: 'updated_app' }

      expect(response).to have_gitlab_http_status(:ok)
      expect(json_response['granular_scopes']).to contain_exactly(
        a_hash_including('access' => 'selected_memberships', 'group_id' => subgroup.id)
      )
      expect(declared_set(granular_application))
        .to contain_exactly(['selected_memberships', subgroup.id, ['read_member_role']])
    end

    context 'with granular_scopes' do
      let(:target) { application }
      let(:granular_scopes) do
        [
          { access: 'user', permissions: ['execute_mcp_tool'] },
          { access: 'selected_memberships', permissions: ['read_member_role'], project_ids: [project.id] }
        ]
      end

      let(:params) { { name: 'updated_app', granular_scopes: granular_scopes } }

      subject(:update_application) do
        put api("/groups/#{group.id}/applications/#{target.id}", owner), params: params, as: :json
      end

      shared_examples 'rejects the declaration' do |status, message|
        it "returns #{status} and changes nothing" do
          expect { update_application }
            .to not_change { target.reload.name }
            .and not_change { target.reload.scopes.to_a }
            .and not_change { declared_set(target) }

          expect(response).to have_gitlab_http_status(status)
          expect(json_response['message']).to eq(message)
        end
      end

      it 'declares the set on a legacy application' do
        allow(::Gitlab::Audit::Auditor).to receive(:audit).and_call_original
        expect(::Gitlab::Audit::Auditor).to receive(:audit)
          .with(hash_including(name: 'oauth_application_granular_scopes_updated', scope: group, target: application))
          .and_call_original

        update_application

        expect(response).to have_gitlab_http_status(:ok)
        expect(json_response['application_name']).to eq('updated_app')
        expect(json_response).not_to have_key('warnings')
        expect(json_response['scopes']).to include('granular')
        expect(json_response['granular_scopes']).to contain_exactly(
          a_hash_including('access' => 'user', 'permissions' => ['execute_mcp_tool'],
            'group_id' => nil, 'project_id' => nil),
          a_hash_including('access' => 'selected_memberships', 'permissions' => ['read_member_role'],
            'group_id' => nil, 'project_id' => project.id)
        )
        expect(declared_set(application)).to contain_exactly(
          ['user', nil, ['execute_mcp_tool']],
          ['selected_memberships', project.project_namespace_id, ['read_member_role']]
        )
      end

      context 'when the application already declares a set' do
        let(:target) { granular_application }

        it 'replaces the set' do
          update_application

          expect(response).to have_gitlab_http_status(:ok)
          expect(declared_set(granular_application)).to contain_exactly(
            ['user', nil, ['execute_mcp_tool']],
            ['selected_memberships', project.project_namespace_id, ['read_member_role']]
          )
        end

        context 'when granular_scopes is an empty array' do
          let(:granular_scopes) { [] }

          it 'removes the set' do
            update_application

            expect(response).to have_gitlab_http_status(:ok)
            expect(json_response['granular_scopes']).to eq([])
            expect(json_response['scopes']).to eq(['api'])
            expect(declared_set(granular_application)).to be_empty
          end
        end

        context 'when the update keeps only the granular scope' do
          let(:params) { { scopes: 'granular' } }

          it 'removes the legacy scopes' do
            update_application

            expect(response).to have_gitlab_http_status(:ok)
            expect(json_response['scopes']).to eq(['granular'])
            expect(declared_set(granular_application)).not_to be_empty
          end
        end

        context 'when the update would leave no scopes' do
          let(:params) { { scopes: 'granular', granular_scopes: [] } }

          it 'returns 400 and changes nothing' do
            expect { update_application }.not_to change { declared_set(granular_application) }

            expect(response).to have_gitlab_http_status(:bad_request)
            expect(json_response['message']['base']).to contain_exactly("Scopes can't be blank")
            expect(granular_application.reload.scopes.to_a).to contain_exactly('api', 'granular')
          end
        end
      end

      context 'when no user-level scope grants execute_mcp_tool' do
        let(:granular_scopes) do
          [{ access: 'selected_memberships', permissions: ['read_member_role'], group_ids: [subgroup.id] }]
        end

        it 'updates the application with a warning' do
          update_application

          expect(response).to have_gitlab_http_status(:ok)
          expect(json_response['warnings']).to contain_exactly(
            'Tokens cannot use the MCP server without a user-level scope granting execute_mcp_tool.'
          )
        end
      end

      context 'with a project outside the owning group' do
        let(:granular_scopes) do
          [{ access: 'selected_memberships', permissions: ['read_member_role'],
             project_ids: [create(:project, group: other_group).id] }]
        end

        it_behaves_like 'rejects the declaration', :not_found,
          'A selected group or project cannot be a boundary for this application.'
      end

      context 'with an access level a group application cannot declare' do
        let(:granular_scopes) { [{ access: 'all_memberships', permissions: ['read_member_role'] }] }

        it_behaves_like 'rejects the declaration', :bad_request,
          'One or more access levels are not allowed for this type of application.'
      end

      context 'when the granular_oauth_tokens feature flag is disabled' do
        let(:target) { granular_application }

        before do
          stub_feature_flags(granular_oauth_tokens: false)
        end

        it_behaves_like 'rejects the declaration', :not_found, 'Fine-grained OAuth tokens are disabled.'
      end

      context 'when authenticating with a granular token' do
        let_it_be(:calling_token) do
          create(:granular_pat, user: owner, boundary: ::Authz::Boundary.for(group),
            permissions: [:update_oauth_application])
        end

        subject(:update_application) do
          put api("/groups/#{group.id}/applications/#{target.id}", personal_access_token: calling_token),
            params: params, as: :json
        end

        context 'when the requested scopes exceed the token' do
          it_behaves_like 'rejects the declaration', :forbidden,
            'A granular token can only create tokens with equal or lesser permissions.'
        end

        context 'when the requested scopes fit within the token' do
          let(:granular_scopes) do
            [{ access: 'selected_memberships', permissions: ['update_oauth_application'], group_ids: [subgroup.id] }]
          end

          it 'declares the set' do
            update_application

            expect(response).to have_gitlab_http_status(:ok)
            expect(declared_set(application))
              .to contain_exactly(['selected_memberships', subgroup.id, ['update_oauth_application']])
          end
        end
      end
    end

    it 'returns 404 for an application owned by another group' do
      put api("/groups/#{group.id}/applications/#{other_group_application.id}", owner), params: {
        name: 'updated_app'
      }

      expect(response).to have_gitlab_http_status(:not_found)
      expect(other_group_application.reload.name).not_to eq('updated_app')
    end

    it 'returns 403 for a maintainer' do
      put api("/groups/#{group.id}/applications/#{application.id}", maintainer), params: {
        name: 'updated_app'
      }

      expect(response).to have_gitlab_http_status(:forbidden)
      expect(application.reload.name).not_to eq('updated_app')
    end

    it 'returns 403 for a non-member on a public group without revealing which applications it owns' do
      [public_group_application, other_group_application].each do |app|
        put api("/groups/#{public_group.id}/applications/#{app.id}", non_member), params: { name: 'updated_app' }

        expect(response).to have_gitlab_http_status(:forbidden)
      end

      expect(public_group_application.reload.name).not_to eq('updated_app')
    end

    it 'returns 401 for an unauthenticated user' do
      put api("/groups/#{group.id}/applications/#{application.id}"), params: {
        name: 'updated_app'
      }

      expect(response).to have_gitlab_http_status(:unauthorized)
      expect(application.reload.name).not_to eq('updated_app')
    end
  end

  describe 'DELETE /groups/:id/applications/:application_id' do
    let(:app_to_delete) { create(:oauth_application, :group_owned, owner: group) }

    it_behaves_like 'authorizing granular token permissions', :delete_oauth_application,
      expected_success_status: :no_content do
      let(:user) { owner }
      let(:boundary_object) { group }
      let(:request) do
        delete api("/groups/#{group.id}/applications/#{app_to_delete.id}", personal_access_token: pat)
      end
    end

    it 'deletes the application for an owner' do
      delete api("/groups/#{group.id}/applications/#{app_to_delete.id}", owner)

      expect(response).to have_gitlab_http_status(:no_content)
      expect(Authn::OauthApplication.find_by(id: app_to_delete.id)).to be_nil
    end

    it 'returns 400 when the application cannot be deleted' do
      allow_next_instance_of(Authn::Applications::DestroyService) do |service|
        allow(service).to receive(:execute) do
          app_to_delete.tap { |app| app.errors.add(:base, 'Cannot delete application') }
        end
      end

      delete api("/groups/#{group.id}/applications/#{app_to_delete.id}", owner)

      expect(response).to have_gitlab_http_status(:bad_request)
      expect(json_response['message']['base']).to contain_exactly('Cannot delete application')
      expect(Authn::OauthApplication.find_by(id: app_to_delete.id)).not_to be_nil
    end

    it 'returns 404 for an application owned by another group' do
      delete api("/groups/#{group.id}/applications/#{other_group_application.id}", owner)

      expect(response).to have_gitlab_http_status(:not_found)
      expect(Authn::OauthApplication.find_by(id: other_group_application.id)).not_to be_nil
    end

    it 'returns 403 for a maintainer' do
      delete api("/groups/#{group.id}/applications/#{app_to_delete.id}", maintainer)

      expect(response).to have_gitlab_http_status(:forbidden)
      expect(Authn::OauthApplication.find_by(id: app_to_delete.id)).not_to be_nil
    end

    it 'returns 403 for a non-member on a public group without revealing which applications it owns' do
      [public_group_application, other_group_application].each do |app|
        delete api("/groups/#{public_group.id}/applications/#{app.id}", non_member)

        expect(response).to have_gitlab_http_status(:forbidden)
      end

      expect(Authn::OauthApplication.find_by(id: public_group_application.id)).not_to be_nil
    end

    it 'returns 401 for an unauthenticated user' do
      delete api("/groups/#{group.id}/applications/#{app_to_delete.id}")

      expect(response).to have_gitlab_http_status(:unauthorized)
      expect(Authn::OauthApplication.find_by(id: app_to_delete.id)).not_to be_nil
    end
  end
end
