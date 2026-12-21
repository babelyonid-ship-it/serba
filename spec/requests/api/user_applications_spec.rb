# frozen_string_literal: true

require 'spec_helper'

RSpec.describe API::UserApplications, :aggregate_failures, feature_category: :system_access do
  let_it_be(:user) { create(:user, :with_namespace) }
  let_it_be(:application) { create(:oauth_application, owner: user) }
  let_it_be(:other_application) { create(:oauth_application) } # owner: nil (admin application)
  let_it_be(:group) { create(:group) }
  let_it_be(:group_application) { create(:oauth_application, :group_owned, owner: group) }

  before_all do
    group.add_owner(user)
  end

  describe 'GET /user/applications' do
    it_behaves_like 'authorizing granular token permissions', :read_oauth_application do
      let(:boundary_object) { :user }
      let(:request) { get api('/user/applications', personal_access_token: pat) }
    end

    it 'returns the user applications' do
      get api('/user/applications', user)

      expect(response).to have_gitlab_http_status(:ok)
    end

    it 'returns 401 for unauthorized user' do
      get api('/user/applications')

      expect(response).to have_gitlab_http_status(:unauthorized)
    end
  end

  describe 'GET /user/applications/:id' do
    it_behaves_like 'authorizing granular token permissions', :read_oauth_application do
      let(:boundary_object) { :user }
      let(:request) { get api("/user/applications/#{application.id}", personal_access_token: pat) }
    end

    it 'returns the application' do
      get api("/user/applications/#{application.id}", user)

      expect(response).to have_gitlab_http_status(:ok)
      expect(json_response['id']).to eq(application.id)
    end

    it 'returns 404 for an application not owned by the user' do
      get api("/user/applications/#{other_application.id}", user)

      expect(response).to have_gitlab_http_status(:not_found)
    end

    it 'returns 404 for an application owned by a group the user owns' do
      get api("/user/applications/#{group_application.id}", user)

      expect(response).to have_gitlab_http_status(:not_found)
    end
  end

  describe 'POST /user/applications' do
    it_behaves_like 'authorizing granular token permissions', :create_oauth_application do
      let(:boundary_object) { :user }
      let(:request) do
        post api('/user/applications', personal_access_token: pat), params: {
          name: 'test_app',
          redirect_uri: 'https://example.com/callback',
          scopes: 'api',
          confidential: false
        }
      end
    end

    it 'creates a new application' do
      post api('/user/applications', user), params: {
        name: 'test_app',
        redirect_uri: 'https://example.com/callback',
        scopes: 'api',
        confidential: false
      }

      expect(response).to have_gitlab_http_status(:created)
      expect(json_response['application_name']).to eq('test_app')
      expect(json_response['callback_url']).to eq('https://example.com/callback')
      expect(json_response['confidential']).to be(false)
      expect(json_response['secret']).to be_present # should return secret on creation
      expect(json_response['application_id']).to be_present

      app = Authn::OauthApplication.last
      expect(app.owner).to eq(user)
    end

    it 'returns validation errors' do
      post api('/user/applications', user), params: {
        name: 'test_app',
        redirect_uri: 'invalid url',
        scopes: 'api'
      }

      expect(response).to have_gitlab_http_status(:bad_request)
      expect(json_response['message']['redirect_uri']).to be_present
    end

    context 'with granular_scopes' do
      let_it_be(:project) { create(:project, group: group) }
      let_it_be(:private_group) { create(:group, :private) }

      let(:base_params) { { name: 'test_app', redirect_uri: 'https://example.com/callback', scopes: 'api' } }
      let(:granular_scopes) do
        [
          { access: 'user', permissions: ['execute_mcp_tool'] },
          { access: 'all_memberships', permissions: ['read_job'] },
          { access: 'selected_memberships', permissions: ['read_job'], group_ids: [group.id],
            project_ids: [project.id] }
        ]
      end

      let(:params) { base_params.merge(granular_scopes: granular_scopes) }

      subject(:create_application) { post api('/user/applications', user), params: params, as: :json }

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
        expect { create_application }
          .to change { Authn::OauthApplication.count }.by(1)
          .and change { Authz::GranularScope.count }.by(4)

        expect(response).to have_gitlab_http_status(:created)
        expect(json_response['secret']).to be_present
        expect(json_response).not_to have_key('warnings')
        expect(json_response['scopes']).to contain_exactly('api', 'granular')
        expect(json_response['granular_scopes']).to contain_exactly(
          a_hash_including('access' => 'user', 'permissions' => ['execute_mcp_tool'],
            'group_id' => nil, 'project_id' => nil),
          a_hash_including('access' => 'all_memberships', 'permissions' => ['read_job'],
            'group_id' => nil, 'project_id' => nil),
          a_hash_including('access' => 'selected_memberships', 'permissions' => ['read_job'],
            'group_id' => group.id, 'project_id' => nil),
          a_hash_including('access' => 'selected_memberships', 'permissions' => ['read_job'],
            'group_id' => nil, 'project_id' => project.id)
        )

        application = Authn::OauthApplication.find(json_response['id'])
        expect(application.owner).to eq(user)
        expect(application.granular_scopes.map { |scope| [scope.access, scope.namespace_id] })
          .to contain_exactly(['user', nil], ['all_memberships', nil],
            ['selected_memberships', group.id], ['selected_memberships', project.project_namespace_id])
      end

      it 'records the declared set in an audit event' do
        allow(::Gitlab::Audit::Auditor).to receive(:audit).and_call_original
        expect(::Gitlab::Audit::Auditor).to receive(:audit)
          .with(a_hash_including(name: 'oauth_application_granular_scopes_updated', author: user, scope: user))
          .and_call_original

        create_application

        expect(response).to have_gitlab_http_status(:created)
      end

      context 'when no user-level scope grants execute_mcp_tool' do
        let(:granular_scopes) { [{ access: 'all_memberships', permissions: ['read_job'] }] }

        it 'creates the application with a warning' do
          create_application

          expect(response).to have_gitlab_http_status(:created)
          expect(json_response['warnings']).to contain_exactly(
            'Tokens cannot use the MCP server without a user-level scope granting execute_mcp_tool.'
          )
        end
      end

      context 'when granular_scopes is not sent' do
        let(:params) { base_params }

        it 'creates the application with an empty granular scopes list' do
          expect { create_application }
            .to change { Authn::OauthApplication.count }.by(1)
            .and not_change { Authz::GranularScope.count }

          expect(response).to have_gitlab_http_status(:created)
          expect(json_response['granular_scopes']).to eq([])
          expect(json_response['scopes']).to eq(['api'])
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

      context 'with personal_projects access' do
        let(:granular_scopes) { [{ access: 'personal_projects', permissions: ['read_job'] }] }

        it 'returns 400 from parameter validation and creates nothing', :aggregate_failures do
          expect { create_application }
            .to not_change { Authn::OauthApplication.count }
            .and not_change { Authz::GranularScope.count }

          expect(response).to have_gitlab_http_status(:bad_request)
          expect(json_response['error']).to eq('granular_scopes[0][access] does not have a valid value')
        end
      end

      context 'with a group the user cannot read' do
        let(:granular_scopes) do
          [{ access: 'selected_memberships', permissions: ['read_job'], group_ids: [private_group.id] }]
        end

        it_behaves_like 'rejects the declaration', :not_found,
          'A selected group or project cannot be a boundary for this application.'
      end

      context 'with two scopes for the same access level' do
        let(:granular_scopes) do
          [{ access: 'user', permissions: ['execute_mcp_tool'] }, { access: 'user', permissions: ['read_job'] }]
        end

        it_behaves_like 'rejects the declaration', :bad_request,
          'The application cannot have multiple granular scopes with the same access level'
      end

      context 'when the application itself is invalid' do
        let(:params) { base_params.merge(redirect_uri: 'http://', granular_scopes: granular_scopes) }

        it 'returns the model validation error and declares nothing' do
          expect { create_application }.not_to change { Authz::GranularScope.count }

          expect(response).to have_gitlab_http_status(:bad_request)
          expect(json_response['message']['redirect_uri']).to be_present
        end
      end

      context 'when the granular_oauth_tokens feature flag is disabled' do
        before do
          stub_feature_flags(granular_oauth_tokens: false)
        end

        it_behaves_like 'rejects the declaration', :not_found, 'Fine-grained OAuth tokens are disabled.'

        context 'when granular_scopes is an empty array' do
          let(:granular_scopes) { [] }

          it_behaves_like 'rejects the declaration', :not_found, 'Fine-grained OAuth tokens are disabled.'
        end

        it 'still creates an application when granular_scopes is not sent' do
          expect { post api('/user/applications', user), params: base_params, as: :json }
            .to change { Authn::OauthApplication.count }.by(1)

          expect(response).to have_gitlab_http_status(:created)
          expect(json_response).not_to have_key('granular_scopes')
        end
      end

      context 'when authenticating with a granular token' do
        let_it_be(:calling_token) do
          create(:granular_pat, user: user, boundary: ::Authz::Boundary.for(:user),
            permissions: [:create_oauth_application])
        end

        subject(:create_application) do
          post api('/user/applications', personal_access_token: calling_token), params: params, as: :json
        end

        context 'when the requested scopes exceed the token' do
          let(:granular_scopes) { [{ access: 'user', permissions: ['read_member_role'] }] }

          it_behaves_like 'rejects the declaration', :forbidden,
            'A granular token can only create tokens with equal or lesser permissions.'
        end

        context 'when the requested scopes fit within the token' do
          let(:granular_scopes) { [{ access: 'user', permissions: ['create_oauth_application'] }] }

          it 'creates the application' do
            expect { create_application }.to change { Authn::OauthApplication.count }.by(1)

            expect(response).to have_gitlab_http_status(:created)
            expect(json_response['granular_scopes']).to contain_exactly(
              a_hash_including('access' => 'user', 'permissions' => ['create_oauth_application'])
            )
          end
        end
      end
    end
  end

  describe 'PUT /user/applications/:id' do
    it_behaves_like 'authorizing granular token permissions', :update_oauth_application do
      let(:boundary_object) { :user }
      let(:request) do
        put api("/user/applications/#{application.id}", personal_access_token: pat), params: {
          name: 'updated_app'
        }
      end
    end

    it 'updates an application' do
      put api("/user/applications/#{application.id}", user), params: {
        name: 'updated_app'
      }

      expect(response).to have_gitlab_http_status(:ok)
      expect(json_response['application_name']).to eq('updated_app')

      expect(application.reload.name).to eq('updated_app')
    end

    it 'returns 404 for application not owned by user' do
      put api("/user/applications/#{other_application.id}", user), params: {
        name: 'updated_app'
      }

      expect(response).to have_gitlab_http_status(:not_found)
      expect(other_application.reload.name).not_to eq('updated_app')
    end

    it 'returns 404 for an application owned by a group the user owns' do
      put api("/user/applications/#{group_application.id}", user), params: {
        name: 'updated_app'
      }

      expect(response).to have_gitlab_http_status(:not_found)
      expect(group_application.reload.name).not_to eq('updated_app')
    end

    it 'returns validation errors on invalid update' do
      put api("/user/applications/#{application.id}", user), params: {
        name: ''
      }

      expect(response).to have_gitlab_http_status(:bad_request)
      expect(json_response['message']['name']).to be_present
    end

    context 'with granular_scopes' do
      let_it_be(:project) { create(:project, group: group) }
      let_it_be(:private_group) { create(:group, :private) }

      let(:user_application) { create(:oauth_application, owner: user, name: 'original_app', scopes: 'api') }
      let(:path) { "/user/applications/#{user_application.id}" }
      let(:granular_scopes) do
        [
          { access: 'user', permissions: ['execute_mcp_tool'] },
          { access: 'all_memberships', permissions: ['read_job'] },
          { access: 'selected_memberships', permissions: ['read_job'], group_ids: [group.id],
            project_ids: [project.id] }
        ]
      end

      let(:params) { { name: 'updated_app', granular_scopes: granular_scopes } }

      subject(:update_application) { put api(path, user), params: params, as: :json }

      def declared
        user_application.reload.granular_scopes.map { |scope| [scope.access, scope.namespace_id] }
      end

      shared_examples 'rejects the declaration' do |status, message|
        it "returns #{status} and changes nothing" do
          scopes_before = user_application.scopes.to_a

          expect { update_application }.not_to change { declared }

          expect(response).to have_gitlab_http_status(status)
          expect(json_response['message']).to eq(message)
          expect(user_application.reload.name).to eq('original_app')
          expect(user_application.scopes.to_a).to eq(scopes_before)
        end
      end

      it 'updates the application and declares its granular scopes' do
        update_application

        expect(response).to have_gitlab_http_status(:ok)
        expect(json_response).not_to have_key('warnings')
        expect(json_response['application_name']).to eq('updated_app')
        expect(json_response['scopes']).to contain_exactly('api', 'granular')
        expect(json_response['granular_scopes']).to contain_exactly(
          a_hash_including('access' => 'user', 'permissions' => ['execute_mcp_tool'],
            'group_id' => nil, 'project_id' => nil),
          a_hash_including('access' => 'all_memberships', 'permissions' => ['read_job'],
            'group_id' => nil, 'project_id' => nil),
          a_hash_including('access' => 'selected_memberships', 'permissions' => ['read_job'],
            'group_id' => group.id, 'project_id' => nil),
          a_hash_including('access' => 'selected_memberships', 'permissions' => ['read_job'],
            'group_id' => nil, 'project_id' => project.id)
        )
        expect(declared).to contain_exactly(['user', nil], ['all_memberships', nil],
          ['selected_memberships', group.id], ['selected_memberships', project.project_namespace_id])
      end

      context 'when the application already declares a set' do
        let(:user_application) do
          create(:oauth_application, :granular, owner: user, name: 'original_app', scopes: 'api',
            boundary: Authz::Boundary.for(group), permissions: ['read_job'])
        end

        let(:granular_scopes) { [{ access: 'user', permissions: ['execute_mcp_tool'] }] }

        it 'replaces the set' do
          update_application

          expect(response).to have_gitlab_http_status(:ok)
          expect(json_response['granular_scopes']).to contain_exactly(
            a_hash_including('access' => 'user', 'permissions' => ['execute_mcp_tool'])
          )
          expect(declared).to contain_exactly(['user', nil])
        end

        it 'keeps the set and lists it when granular_scopes is not sent' do
          put api(path, user), params: { name: 'updated_app' }, as: :json

          expect(response).to have_gitlab_http_status(:ok)
          expect(json_response['granular_scopes']).to contain_exactly(
            a_hash_including('access' => 'selected_memberships', 'group_id' => group.id)
          )
          expect(declared).to contain_exactly(['selected_memberships', group.id])
        end

        context 'when granular_scopes is an empty array' do
          let(:granular_scopes) { [] }

          it 'clears the set' do
            update_application

            expect(response).to have_gitlab_http_status(:ok)
            expect(json_response['granular_scopes']).to eq([])
            expect(json_response['scopes']).to eq(['api'])
            expect(declared).to be_empty
          end
        end

        context 'when the application has no other scope' do
          let(:user_application) do
            create(:oauth_application, :granular, owner: user, name: 'original_app', scopes: '',
              boundary: Authz::Boundary.for(group), permissions: ['read_job'])
          end

          let(:granular_scopes) { [] }

          it 'refuses to clear the set without legacy scopes' do
            expect { update_application }.not_to change { declared }

            expect(response).to have_gitlab_http_status(:bad_request)
            expect(json_response['message']['base']).to contain_exactly("Scopes can't be blank")
            expect(user_application.reload.name).to eq('original_app')
          end
        end
      end

      context 'when no user-level scope grants execute_mcp_tool' do
        let(:granular_scopes) { [{ access: 'all_memberships', permissions: ['read_job'] }] }

        it 'updates the application with a warning' do
          update_application

          expect(response).to have_gitlab_http_status(:ok)
          expect(json_response['warnings']).to contain_exactly(
            'Tokens cannot use the MCP server without a user-level scope granting execute_mcp_tool.'
          )
        end
      end

      context 'with personal_projects access' do
        let(:granular_scopes) { [{ access: 'personal_projects', permissions: ['read_job'] }] }

        it 'returns 400 from parameter validation and changes nothing', :aggregate_failures do
          expect { update_application }.not_to change { declared }

          expect(response).to have_gitlab_http_status(:bad_request)
          expect(json_response['error']).to eq('granular_scopes[0][access] does not have a valid value')
          expect(user_application.reload.name).to eq('original_app')
        end
      end

      context 'with a group the user cannot read' do
        let(:granular_scopes) do
          [{ access: 'selected_memberships', permissions: ['read_job'], group_ids: [private_group.id] }]
        end

        it_behaves_like 'rejects the declaration', :not_found,
          'A selected group or project cannot be a boundary for this application.'
      end

      context 'with two scopes for the same access level' do
        let(:granular_scopes) do
          [{ access: 'user', permissions: ['execute_mcp_tool'] }, { access: 'user', permissions: ['read_job'] }]
        end

        it_behaves_like 'rejects the declaration', :bad_request,
          'The application cannot have multiple granular scopes with the same access level'
      end

      context 'when the granular_oauth_tokens feature flag is disabled' do
        before do
          stub_feature_flags(granular_oauth_tokens: false)
        end

        it_behaves_like 'rejects the declaration', :not_found, 'Fine-grained OAuth tokens are disabled.'

        it 'still updates an application when granular_scopes is not sent' do
          put api(path, user), params: { name: 'updated_app' }, as: :json

          expect(response).to have_gitlab_http_status(:ok)
          expect(json_response['application_name']).to eq('updated_app')
          expect(json_response).not_to have_key('granular_scopes')
        end
      end

      context 'when the application belongs to another user' do
        let(:user_application) do
          create(:oauth_application, :granular, owner: create(:user), name: 'original_app', scopes: 'api',
            permissions: ['read_job'], boundary: Authz::Boundary.for(:user))
        end

        it 'returns 404 and changes nothing' do
          expect { update_application }.not_to change { declared }

          expect(response).to have_gitlab_http_status(:not_found)
          expect(user_application.reload.name).to eq('original_app')
        end
      end

      context 'when authenticating with a granular token' do
        let_it_be(:calling_token) do
          create(:granular_pat, user: user, boundary: ::Authz::Boundary.for(:user),
            permissions: [:update_oauth_application])
        end

        subject(:update_application) do
          put api(path, personal_access_token: calling_token), params: params, as: :json
        end

        context 'when the requested scopes exceed the token' do
          let(:granular_scopes) { [{ access: 'user', permissions: ['read_member_role'] }] }

          it_behaves_like 'rejects the declaration', :forbidden,
            'A granular token can only create tokens with equal or lesser permissions.'
        end

        context 'when the requested scopes fit within the token' do
          let(:granular_scopes) { [{ access: 'user', permissions: ['update_oauth_application'] }] }

          it 'updates the application' do
            update_application

            expect(response).to have_gitlab_http_status(:ok)
            expect(declared).to contain_exactly(['user', nil])
          end
        end
      end
    end
  end

  describe 'DELETE /user/applications/:id' do
    let(:app_to_delete) { create(:oauth_application, owner: user) }

    it_behaves_like 'authorizing granular token permissions', :delete_oauth_application do
      let(:boundary_object) { :user }
      let(:request) { delete api("/user/applications/#{app_to_delete.id}", personal_access_token: pat) }
    end

    it 'deletes the application' do
      delete api("/user/applications/#{app_to_delete.id}", user)

      expect(response).to have_gitlab_http_status(:no_content)
      expect(Authn::OauthApplication.find_by(id: app_to_delete.id)).to be_nil
    end

    it 'returns 404 for application not owned by user' do
      delete api("/user/applications/#{other_application.id}", user)

      expect(response).to have_gitlab_http_status(:not_found)
      expect(Authn::OauthApplication.find_by(id: other_application.id)).not_to be_nil
    end

    it 'returns 404 for an application owned by a group the user owns' do
      delete api("/user/applications/#{group_application.id}", user)

      expect(response).to have_gitlab_http_status(:not_found)
      expect(Authn::OauthApplication.find_by(id: group_application.id)).not_to be_nil
    end
  end
end
