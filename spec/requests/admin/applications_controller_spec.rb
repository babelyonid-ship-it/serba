# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Admin::ApplicationsController, :enable_admin_mode, feature_category: :system_access do
  let_it_be(:admin) { create(:admin) }
  let_it_be(:application) { create(:oauth_application, owner_id: nil, owner_type: nil) }
  let_it_be(:show_path) { admin_application_path(application) }
  let_it_be(:create_path) { admin_applications_path }

  before do
    sign_in(admin)
  end

  include_examples 'applications controller - GET #show'

  context 'on GET #new' do
    def perform_scopes_action
      get new_admin_application_path
    end

    include_examples 'applications controller - scopes include mcp'
  end

  context 'on GET #edit' do
    def perform_scopes_action
      get edit_admin_application_path(application)
    end

    include_examples 'applications controller - scopes include mcp'
  end

  include_examples 'applications controller - POST #create'

  describe 'granular scopes' do
    let_it_be(:group) { create(:group) }
    let_it_be(:project) { create(:project) }

    let(:granular_scope_params) do
      {
        granular_scopes: {
          '0' => { access: 'USER', permissions: ['execute_mcp_tool'] },
          '1' => { access: 'INSTANCE', permissions: ['create_member_role'] },
          '2' => { access: 'ALL_MEMBERSHIPS', permissions: ['read_member_role'] },
          '3' => { access: 'SELECTED_MEMBERSHIPS', permissions: ['read_member_role'],
                   resource_ids: [group.to_global_id.to_s, project.to_global_id.to_s] }
        }
      }
    end

    def declared(application)
      application.reload.granular_scopes.map { |scope| [scope.access, scope.namespace_id] }
    end

    def picker_element
      Nokogiri::HTML(response.body).at_css('#js-oauth-application-granular-scopes')
    end

    def picker_scopes
      Gitlab::Json::SafeParser.parse(picker_element['data-initial-scopes'])
    end

    def picker_namespace(record, typename)
      { 'id' => record.to_global_id.to_s, '__typename' => typename, 'name' => record.name,
        'fullPath' => record.full_path }
    end

    def application_declaring(permissions_by_boundary)
      create(:oauth_application, :without_owner, scopes: 'api').tap do |app|
        permissions_by_boundary.each do |boundary, permissions|
          scope = create(:granular_scope, boundary: Authz::Boundary.for(boundary), permissions: permissions)
          create(:oauth_application_granular_scope, application: app, granular_scope: scope)
        end
      end
    end

    describe 'GET #new' do
      it 'mounts the picker with the levels an instance application may declare', :aggregate_failures do
        get new_admin_application_path

        expect(picker_element['data-allowed-access-levels'])
          .to eq('["USER","INSTANCE","ALL_MEMBERSHIPS","SELECTED_MEMBERSHIPS"]')
        expect(picker_element['data-group-full-path']).to be_nil
        expect(picker_element['data-initial-scopes']).to eq('[]')
      end

      context 'when the feature flag is disabled' do
        before do
          stub_feature_flags(granular_oauth_tokens: false)
        end

        it 'does not mount the picker' do
          get new_admin_application_path

          expect(picker_element).to be_nil
        end
      end
    end

    describe 'GET #show' do
      it 'lists the declared fine-grained permissions', :aggregate_failures do
        application = application_declaring(
          :instance => ['create_member_role'], :all_memberships => ['read_member_role'], group => ['read_member_role']
        )

        get admin_application_path(application)

        expect(response.body).to include('Fine-grained permissions')
        expect(response.body).to include('Global permissions', 'Member Role: Create')
        expect(response.body).to include('All groups and projects I have access to, including future ones')
        expect(response.body).to include(group.full_path)
      end

      it 'has no fine-grained permissions row for a legacy application' do
        get show_path

        expect(response.body).not_to include('Fine-grained permissions')
      end

      context 'when the feature flag is disabled' do
        before do
          stub_feature_flags(granular_oauth_tokens: false)
        end

        it 'has no fine-grained permissions row' do
          get admin_application_path(application_declaring(instance: ['create_member_role']))

          expect(response.body).not_to include('Fine-grained permissions')
        end
      end
    end

    describe 'POST #create' do
      let(:create_params) { attributes_for(:application, confidential: false, scopes: ['api']) }

      subject(:create_application) do
        post create_path, params: { authn_oauth_application: create_params.merge(granular_scope_params) }
      end

      def created_application
        Authn::OauthApplication.find_by!(name: create_params[:name])
      end

      it 'declares every access level on the new instance application', :aggregate_failures do
        create_application

        expect(response).to have_gitlab_http_status(:ok)
        expect(created_application.owner).to be_nil
        expect(declared(created_application)).to contain_exactly(
          ['user', nil], ['instance', nil], ['all_memberships', nil],
          ['selected_memberships', group.id], ['selected_memberships', project.project_namespace_id]
        )
        expect(created_application.scopes.to_a).to contain_exactly('api', 'granular')
        expect(flash[:warning]).to be_nil
      end

      context 'without a user scope granting execute_mcp_tool' do
        let(:granular_scope_params) do
          { granular_scopes: { '0' => { access: 'INSTANCE', permissions: ['create_member_role'] } } }
        end

        it 'creates the application and shows the warning', :aggregate_failures do
          create_application

          expect(declared(created_application)).to contain_exactly(['instance', nil])
          expect(response.body).to include('Tokens cannot use the MCP server without a user-level scope')
        end
      end

      context 'when the declaration is refused' do
        let(:granular_scope_params) do
          { granular_scopes: { '0' => { access: 'SELECTED_MEMBERSHIPS', permissions: ['read_member_role'],
                                        resource_ids: ['gid://gitlab/Group/0'] } } }
        end

        it 'creates nothing and renders the form with the reason and the posted scopes', :aggregate_failures do
          expect { create_application }.not_to change { Authn::OauthApplication.count }

          expect(response).to have_gitlab_http_status(:ok)
          expect(response.body).to include('A selected group or project cannot be a boundary for this application.')
          expect(picker_scopes).to eq([
            { 'access' => 'SELECTED_MEMBERSHIPS', 'permissions' => ['read_member_role'], 'namespaces' => [] }
          ])
        end
      end

      context 'when the application is invalid' do
        let(:create_params) { attributes_for(:application, name: '', confidential: false, scopes: ['api']) }

        it 'hands the posted scopes back to the picker with the namespaces resolved' do
          create_application

          expect(picker_scopes).to eq([
            { 'access' => 'USER', 'permissions' => ['execute_mcp_tool'], 'namespaces' => [] },
            { 'access' => 'INSTANCE', 'permissions' => ['create_member_role'], 'namespaces' => [] },
            { 'access' => 'ALL_MEMBERSHIPS', 'permissions' => ['read_member_role'], 'namespaces' => [] },
            {
              'access' => 'SELECTED_MEMBERSHIPS',
              'permissions' => ['read_member_role'],
              'namespaces' => [picker_namespace(group, 'Group'), picker_namespace(project, 'Project')]
            }
          ])
        end
      end

      context 'when the feature flag is disabled' do
        before do
          stub_feature_flags(granular_oauth_tokens: false)
        end

        it 'ignores the posted scopes', :aggregate_failures do
          create_application

          expect(response).to have_gitlab_http_status(:ok)
          expect(declared(created_application)).to be_empty
        end
      end
    end

    describe 'GET #edit' do
      it 'prefills the picker with the declared set' do
        application = application_declaring(
          :all_memberships => ['read_member_role'], group => ['read_member_role'], project => ['read_member_role']
        )

        get edit_admin_application_path(application)

        expect(picker_scopes).to contain_exactly(
          { 'access' => 'ALL_MEMBERSHIPS', 'permissions' => ['read_member_role'], 'namespaces' => [] },
          {
            'access' => 'SELECTED_MEMBERSHIPS',
            'permissions' => ['read_member_role'],
            'namespaces' => contain_exactly(picker_namespace(group, 'Group'), picker_namespace(project, 'Project'))
          }
        )
      end

      it 'does not mount the picker for a dynamically registered application' do
        get edit_admin_application_path(create(:oauth_application, :dynamic))

        expect(picker_element).to be_nil
      end

      it 'does not mount the picker for an application registered from a Client ID Metadata Document' do
        get edit_admin_application_path(create(:oauth_application, :without_owner,
          cimd_url: 'https://example.com/client.json', confidential: false))

        expect(picker_element).to be_nil
      end
    end

    describe 'PATCH #update' do
      let_it_be_with_reload(:granular_application) do
        create(:oauth_application, :granular, :without_owner, name: 'Original', scopes: 'api',
          boundary: Authz::Boundary.for(group), permissions: ['read_member_role'])
      end

      let(:update_params) { { name: 'Renamed', scopes: ['read_user'] } }

      subject(:update_application) do
        patch admin_application_path(granular_application),
          params: { authn_oauth_application: update_params.merge(granular_scope_params) }
      end

      it 'replaces the declared set', :aggregate_failures do
        update_application

        expect(response).to redirect_to(admin_application_path(granular_application))
        expect(flash[:warning]).to be_nil
        expect(granular_application.reload.name).to eq('Renamed')
        expect(granular_application.scopes.to_a).to contain_exactly('read_user', 'granular')
        expect(declared(granular_application)).to contain_exactly(
          ['user', nil], ['instance', nil], ['all_memberships', nil],
          ['selected_memberships', group.id], ['selected_memberships', project.project_namespace_id]
        )
      end

      context 'without a user scope granting execute_mcp_tool' do
        let(:granular_scope_params) do
          { granular_scopes: { '0' => { access: 'ALL_MEMBERSHIPS', permissions: ['read_member_role'] } } }
        end

        it 'saves and shows the warning', :aggregate_failures do
          update_application

          expect(response).to redirect_to(admin_application_path(granular_application))
          expect(flash[:warning]).to include('Tokens cannot use the MCP server without a user-level scope')
          expect(declared(granular_application)).to contain_exactly(['all_memberships', nil])
        end
      end

      context 'without fine-grained permissions' do
        let(:granular_scope_params) { {} }

        it 'clears the declared set and makes the application legacy', :aggregate_failures do
          update_application

          expect(response).to redirect_to(admin_application_path(granular_application))
          expect(granular_application.reload.scopes.to_a).to eq(['read_user'])
          expect(declared(granular_application)).to be_empty
        end
      end

      context 'when the picker keeps a declared set it cannot show' do
        let(:granular_scope_params) do
          { keep_granular_scopes: 'true',
            granular_scopes: { '0' => { access: 'ALL_MEMBERSHIPS', permissions: ['read_member_role'] } } }
        end

        it 'saves the attributes and keeps the declared set and its consents', :aggregate_failures do
          expect(Authz::OauthConsentGrants::RevokeForApplicationWorker).not_to receive(:perform_async)

          update_application

          expect(response).to redirect_to(admin_application_path(granular_application))
          expect(granular_application.reload.name).to eq('Renamed')
          expect(granular_application.scopes.to_a).to contain_exactly('read_user', 'granular')
          expect(declared(granular_application)).to contain_exactly(['selected_memberships', group.id])
        end
      end

      context 'when the declaration is refused' do
        let(:granular_scope_params) do
          { granular_scopes: { '0' => { access: 'SELECTED_MEMBERSHIPS', permissions: ['read_member_role'],
                                        resource_ids: ['gid://gitlab/Group/0'] } } }
        end

        it 'changes nothing and renders the form with the reason', :aggregate_failures do
          update_application

          expect(response).to have_gitlab_http_status(:ok)
          expect(response.body).to include('A selected group or project cannot be a boundary for this application.')
          expect(granular_application.reload.name).to eq('Original')
          expect(declared(granular_application)).to contain_exactly(['selected_memberships', group.id])
        end
      end

      context 'with a dynamically registered application' do
        let_it_be_with_reload(:dynamic_application) { create(:oauth_application, :dynamic, name: 'Original') }

        it 'renames it' do
          patch admin_application_path(dynamic_application),
            params: { authn_oauth_application: { name: 'Renamed', scopes: ['mcp'] } }

          expect(dynamic_application.reload.name).to eq('Renamed')
        end
      end

      context 'with an application registered from a Client ID Metadata Document' do
        let_it_be_with_reload(:cimd_application) do
          create(:oauth_application, :without_owner, cimd_url: 'https://example.com/client.json',
            confidential: false, name: 'Original')
        end

        it 'renames it' do
          patch admin_application_path(cimd_application),
            params: { authn_oauth_application: { name: 'Renamed', scopes: ['mcp'] } }

          expect(cimd_application.reload.name).to eq('Renamed')
        end
      end

      context 'when the feature flag is disabled' do
        let(:update_params) { { name: 'Renamed' } }

        before do
          stub_feature_flags(granular_oauth_tokens: false)
        end

        it 'ignores the posted set and keeps the scopes', :aggregate_failures do
          update_application

          expect(response).to redirect_to(admin_application_path(granular_application))
          expect(granular_application.reload.name).to eq('Renamed')
          expect(granular_application.scopes.to_a).to contain_exactly('api', 'granular')
          expect(declared(granular_application)).to contain_exactly(['selected_memberships', group.id])
        end
      end
    end
  end
end
