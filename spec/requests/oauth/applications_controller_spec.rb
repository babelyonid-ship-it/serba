# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Oauth::ApplicationsController, feature_category: :system_access do
  let_it_be(:user) { create(:user, :with_namespace) }
  let_it_be(:application) { create(:oauth_application, owner: user) }
  let(:show_path) { oauth_application_path(application) }
  let(:create_path) { oauth_applications_path }

  before do
    sign_in(user)
  end

  include_examples 'applications controller - GET #show'

  include_examples 'applications controller - POST #create'

  context 'when the uid claim fails on both attempts' do
    include_context 'with claiming tools'

    before do
      allow(claim_service).to receive(:begin_update).and_raise(GRPC::DeadlineExceeded)
    end

    it 'shows the claim error on the form', :aggregate_failures do
      expect do
        post create_path, params: {
          authn_oauth_application: { name: 'Retry test', redirect_uri: 'https://example.com/cb', scopes: ['api'] }
        }
      end.not_to change { Authn::OauthApplication.count }

      expect(response).to have_gitlab_http_status(:ok)
      expect(response.body).to include('Request timed out. Please try again.')
    end
  end

  describe 'GET #show' do
    let_it_be(:granular_application) do
      create(:oauth_application, :granular, owner: user, boundary: Authz::Boundary.for(:all_memberships),
        permissions: ['read_job']).tap do |app|
        create(:oauth_application_granular_scope, application: app,
          granular_scope: create(:granular_scope, boundary: Authz::Boundary.for(:user),
            permissions: ['execute_mcp_tool']))
      end
    end

    it 'lists the declared fine-grained permissions', :aggregate_failures do
      get oauth_application_path(granular_application)

      scopes = Nokogiri::HTML(response.body).css('[data-testid="granular-scope-heading"]').map { |n| n.text.squish }

      expect(response.body).to include('Fine-grained permissions')
      expect(scopes).to contain_exactly('All groups and projects I have access to, including future ones',
        'User permissions')
      expect(response.body).to include('Job: Read', 'MCP tool: Execute')
    end

    it 'has no fine-grained permissions row for a legacy application' do
      get show_path

      expect(response.body).not_to include('Fine-grained permissions')
    end

    context 'when the feature flag is disabled' do
      before do
        stub_feature_flags(granular_oauth_tokens: false)
      end

      it 'has no fine-grained permissions row and does not load the declared scopes', :aggregate_failures do
        recorder = ActiveRecord::QueryRecorder.new { get oauth_application_path(granular_application) }

        expect(response).to have_gitlab_http_status(:ok)
        expect(response.body).not_to include('Fine-grained permissions')
        expect(recorder.log).not_to include(a_string_matching(/granular_scopes/))
      end
    end
  end

  describe 'granular scopes' do
    let_it_be(:member_group) { create(:group, :private, guests: user) }
    let_it_be(:private_group) { create(:group, :private) }

    let(:granular_scope_params) do
      {
        granular_scopes: {
          '0' => { access: 'ALL_MEMBERSHIPS', permissions: ['read_job'] },
          '1' => { access: 'USER', permissions: ['execute_mcp_tool'] }
        }
      }
    end

    let(:refused_scope_params) do
      { granular_scopes: { '0' => { access: 'SELECTED_MEMBERSHIPS', permissions: ['read_member_role'],
                                    resource_ids: [member_group, private_group].map { |g| g.to_global_id.to_s } } } }
    end

    let(:refused_picker_scopes) do
      [{
        'access' => 'SELECTED_MEMBERSHIPS',
        'permissions' => ['read_member_role'],
        'namespaces' => [{
          'id' => member_group.to_global_id.to_s, '__typename' => 'Group', 'name' => member_group.name,
          'fullPath' => member_group.full_path
        }]
      }]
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

    describe 'GET #index' do
      it 'mounts the picker with every access level and no group', :aggregate_failures do
        get oauth_applications_path

        expect(picker_element['data-allowed-access-levels'])
          .to eq('["ALL_MEMBERSHIPS","SELECTED_MEMBERSHIPS","USER","INSTANCE"]')
        expect(picker_element['data-group-full-path']).to be_nil
        expect(picker_element['data-initial-scopes']).to eq('[]')
      end

      context 'when the feature flag is disabled' do
        before do
          stub_feature_flags(granular_oauth_tokens: false)
        end

        it 'does not mount the picker' do
          get oauth_applications_path

          expect(picker_element).to be_nil
        end
      end

      context 'when users cannot add applications' do
        before do
          stub_application_setting(user_oauth_applications: false)
        end

        it 'does not mount the picker' do
          get oauth_applications_path

          expect(picker_element).to be_nil
        end
      end
    end

    describe 'POST #create' do
      let(:create_params) { attributes_for(:application, confidential: false, scopes: ['api']) }
      let(:created_application) { Authn::OauthApplication.find_by!(name: create_params[:name]) }

      subject(:create_application) do
        post create_path, params: { authn_oauth_application: create_params.merge(granular_scope_params) }
      end

      it 'declares the set on the new application and lists it', :aggregate_failures do
        create_application

        expect(response).to have_gitlab_http_status(:ok)
        expect(declared(created_application))
          .to contain_exactly(['all_memberships', nil], ['user', nil])
        expect(created_application.scopes.to_a).to contain_exactly('api', 'granular')
        expect(response.body).to include('Fine-grained permissions', 'Job: Read', 'MCP tool: Execute')
      end

      context 'when the declaration is refused' do
        let(:granular_scope_params) { refused_scope_params }

        it 'creates nothing and renders the form with the reason and the posted set', :aggregate_failures do
          expect { create_application }.not_to change { Authn::OauthApplication.count }

          expect(response).to have_gitlab_http_status(:ok)
          expect(response.body).to include('A selected group or project cannot be a boundary for this application.')
          expect(picker_scopes).to eq(refused_picker_scopes)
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
          expect(created_application.scopes.to_a).to eq(['api'])
        end
      end

      context 'when users cannot add applications' do
        before do
          stub_application_setting(user_oauth_applications: false)
        end

        it 'creates nothing' do
          expect { create_application }.not_to change { Authn::OauthApplication.count }

          expect(response).to redirect_to(user_settings_profile_path)
        end
      end
    end

    context 'with a granular application' do
      let_it_be_with_reload(:granular_application) do
        create(:oauth_application, :granular, owner: user, name: 'Original', scopes: 'api',
          boundary: Authz::Boundary.for(member_group), permissions: ['read_member_role'])
      end

      describe 'GET #edit' do
        it 'prefills the picker with the declared set', :aggregate_failures do
          get edit_oauth_application_path(granular_application)

          expect(response).to have_gitlab_http_status(:ok)
          expect(picker_scopes).to eq(refused_picker_scopes)
        end

        it 'mounts an empty picker for a legacy application' do
          get edit_oauth_application_path(application)

          expect(picker_element['data-initial-scopes']).to eq('[]')
        end

        context 'when the feature flag is disabled' do
          before do
            stub_feature_flags(granular_oauth_tokens: false)
          end

          it 'does not mount the picker' do
            get edit_oauth_application_path(granular_application)

            expect(picker_element).to be_nil
          end
        end
      end

      describe 'PATCH #update' do
        let(:update_params) { { name: 'Renamed', scopes: ['read_user'] } }

        subject(:update_application) do
          patch oauth_application_path(granular_application),
            params: { authn_oauth_application: update_params.merge(granular_scope_params) }
        end

        it 'replaces the declared set and keeps the application mixed', :aggregate_failures do
          update_application

          expect(response).to redirect_to(oauth_application_path(granular_application))
          expect(flash[:notice]).to eq('The application was updated successfully.')
          expect(granular_application.reload.name).to eq('Renamed')
          expect(granular_application.scopes.to_a).to contain_exactly('read_user', 'granular')
          expect(declared(granular_application))
            .to contain_exactly(['all_memberships', nil], ['user', nil])
        end

        context 'without fine-grained permissions' do
          let(:granular_scope_params) { {} }

          it 'clears the declared set and makes the application legacy', :aggregate_failures do
            update_application

            expect(response).to redirect_to(oauth_application_path(granular_application))
            expect(granular_application.reload.scopes.to_a).to eq(['read_user'])
            expect(declared(granular_application)).to be_empty
          end

          context 'without legacy scopes either' do
            let(:update_params) { { name: 'Renamed' } }

            it 'changes nothing and renders the form as it was submitted', :aggregate_failures do
              update_application

              expect(response).to have_gitlab_http_status(:ok)
              expect(response.body).to include('Scopes can&#39;t be blank')
              expect(picker_element['data-initial-scopes']).to eq('[]')
              expect(granular_application.reload.name).to eq('Original')
              expect(declared(granular_application)).to contain_exactly(['selected_memberships', member_group.id])
            end
          end
        end

        context 'when the picker keeps the declared set' do
          let(:granular_scope_params) { { keep_granular_scopes: 'true' } }

          it 'updates the attributes and leaves the declared set alone', :aggregate_failures do
            update_application

            expect(response).to redirect_to(oauth_application_path(granular_application))
            expect(granular_application.reload.name).to eq('Renamed')
            expect(granular_application.scopes.to_a).to contain_exactly('read_user', 'granular')
            expect(declared(granular_application)).to contain_exactly(['selected_memberships', member_group.id])
          end
        end

        context 'when the declaration is refused' do
          let(:granular_scope_params) { refused_scope_params }

          it 'changes nothing and renders the form with the reason and the posted set', :aggregate_failures do
            update_application

            expect(response).to have_gitlab_http_status(:ok)
            expect(response.body)
              .to include('A selected group or project cannot be a boundary for this application.', 'Renamed')
            expect(picker_scopes).to eq(refused_picker_scopes)
            expect(granular_application.reload).to have_attributes(name: 'Original')
            expect(granular_application.scopes.to_a).to contain_exactly('api', 'granular')
            expect(declared(granular_application)).to contain_exactly(['selected_memberships', member_group.id])
          end
        end

        context 'when the feature flag is disabled' do
          let(:update_params) { { name: 'Renamed' } }

          before do
            stub_feature_flags(granular_oauth_tokens: false)
          end

          it 'ignores the posted set and keeps the scopes', :aggregate_failures do
            update_application

            expect(response).to redirect_to(oauth_application_path(granular_application))
            expect(granular_application.reload.name).to eq('Renamed')
            expect(granular_application.scopes.to_a).to contain_exactly('api', 'granular')
            expect(declared(granular_application)).to contain_exactly(['selected_memberships', member_group.id])
          end
        end

        context 'when the application belongs to another user' do
          before do
            sign_in(create(:user))
          end

          it 'returns 404 and changes nothing', :aggregate_failures do
            update_application

            expect(response).to have_gitlab_http_status(:not_found)
            expect(granular_application.reload.name).to eq('Original')
            expect(declared(granular_application)).to contain_exactly(['selected_memberships', member_group.id])
          end
        end

        context 'when users cannot add applications' do
          before do
            stub_application_setting(user_oauth_applications: false)
          end

          it 'changes nothing', :aggregate_failures do
            update_application

            expect(response).to redirect_to(user_settings_profile_path)
            expect(granular_application.reload.name).to eq('Original')
          end
        end
      end
    end
  end

  context 'on GET #index' do
    def perform_scopes_action
      get oauth_applications_path
    end

    include_examples 'applications controller - scopes include mcp'

    describe 'granted fine-grained permissions of authorized applications' do
      let_it_be(:group) { create(:group, :private, developers: user) }
      let_it_be(:project) { create(:project, :private, group: group) }

      # The declared set differs from the grant, so the page must show the grant
      let_it_be(:granular_app) { create(:oauth_application, :granular, permissions: :create_member_role) }
      let_it_be_with_reload(:grant) { create_grant(granular_app, Authz::Boundary.for(group), :read_group) }

      before_all do
        create(:oauth_access_token, :granular, application: granular_app, resource_owner: user)
      end

      def create_grant(app, boundary, permission)
        create(:oauth_consent_grant, user: user, application: app, boundary: boundary, permissions: permission)
      end

      def add_granular_scope(grant, boundary, permission)
        create(:oauth_consent_grant_granular_scope, oauth_consent_grant: grant,
          granular_scope: create(:granular_scope, boundary: boundary, permissions: [permission]))
      end

      def authorized_row(app)
        Nokogiri::HTML(response.body).at_css("#application_#{app.id}").to_html
      end

      it 'lists the permissions in the active consent grant', :aggregate_failures do
        get oauth_applications_path

        expect(authorized_row(granular_app)).to have_testid('granular-scopes', text: group.full_path)
        expect(authorized_row(granular_app)).to have_testid('granular-scopes', text: 'Group: Read')
        expect(authorized_row(granular_app)).not_to have_testid('granular-scopes',
          text: s_('AccessTokens|Global permissions'))
        expect(response.body).not_to have_testid('hidden-granular-scopes')
      end

      it 'counts the granted groups and projects the user cannot view and lists their permissions',
        :aggregate_failures do
        private_group = create(:group, :private)
        private_project = create(:project, :private)
        add_granular_scope(grant, Authz::Boundary.for(private_group), :read_group)
        add_granular_scope(grant, Authz::Boundary.for(private_project), :read_todo)

        get oauth_applications_path

        expect(response.body).not_to include(private_group.full_path)
        expect(response.body).not_to include(private_project.full_path)
        expect(authorized_row(granular_app)).to have_testid('granular-scopes', text: group.full_path)
        expect(authorized_row(granular_app)).to have_testid('hidden-granular-scopes',
          text: "Also granted on 2 groups or projects you can't view.")
        expect(authorized_row(granular_app)).to have_testid('hidden-granular-scopes', text: 'Group: Read')
        expect(authorized_row(granular_app)).to have_testid('hidden-granular-scopes', text: 'Todo: Read')
      end

      it "lists no permissions from another user's grant for the same application" do
        public_group = create(:group, :public)
        create(:oauth_consent_grant, user: create(:user), application: granular_app,
          boundary: Authz::Boundary.for(public_group), permissions: :read_todo)

        get oauth_applications_path

        expect(authorized_row(granular_app)).not_to include(public_group.full_path)
      end

      it 'renders only the hidden scopes note when the user cannot view any granted scope', :aggregate_failures do
        hidden_app = create(:oauth_application, :granular)
        create(:oauth_access_token, :granular, application: hidden_app, resource_owner: user)
        create_grant(hidden_app, Authz::Boundary.for(create(:group, :private)), :read_group)

        get oauth_applications_path

        expect(authorized_row(hidden_app)).not_to have_testid('granular-scopes')
        expect(authorized_row(hidden_app)).to have_testid('hidden-granular-scopes')
      end

      it 'lists no permissions for a legacy application', :aggregate_failures do
        legacy_app = create(:oauth_application, scopes: 'api')
        create(:oauth_access_token, application: legacy_app, resource_owner: user)

        get oauth_applications_path

        expect(authorized_row(legacy_app)).to include('api')
        expect(authorized_row(legacy_app)).not_to have_testid('granular-scopes')
      end

      it 'lists no permissions when the listed token is not granular' do
        other_app = create(:oauth_application, :granular)
        create_grant(other_app, Authz::Boundary.for(group), :read_group)
        create(:oauth_access_token, application: other_app, resource_owner: user, scopes: 'api')

        get oauth_applications_path

        expect(authorized_row(other_app)).not_to have_testid('granular-scopes')
      end

      it 'lists no permissions for a revoked consent grant' do
        grant.revoked!

        get oauth_applications_path

        expect(response.body).not_to have_testid('granular-scopes')
      end

      it 'lists the permissions for an IAM consent of a granular application' do
        consent_app = create(:oauth_application, :granular)
        create_grant(consent_app, Authz::Boundary.for(:user), :execute_mcp_tool)
        create(:oauth_consent, user: user, application: consent_app, granted_scopes: %w[granular])

        get oauth_applications_path

        expect(authorized_row(consent_app)).to have_testid('granular-scopes', text: 'MCP tool: Execute')
      end

      context 'with more authorized applications than fit on a page' do
        let_it_be(:newer_group) { create(:group, :private, developers: user) }
        let_it_be(:newer_app) { create(:oauth_application, :granular) }

        before_all do
          create_grant(newer_app, Authz::Boundary.for(newer_group), :read_group)
          create(:oauth_access_token, :granular, application: newer_app, resource_owner: user,
            created_at: 1.hour.from_now)
        end

        before do
          allow(Kaminari.config).to receive(:default_per_page).and_return(1)
          allow(Ability).to receive(:allowed?).and_call_original
        end

        it 'checks only the groups granted to the applications on the page', :aggregate_failures do
          get oauth_applications_path

          doc = Nokogiri::HTML(response.body)
          expect(doc.at_css("#application_#{newer_app.id}")).to be_present
          expect(doc.at_css("#application_#{granular_app.id}")).to be_nil
          expect(doc.at_css('[data-testid="oauth-authorized-applications"] [data-testid="crud-count"]').text.strip)
            .to eq('2')
          expect(response.body).to include('authorized_page=2')
          expect(Ability).to have_received(:allowed?).with(user, :read_group, newer_group)
          expect(Ability).not_to have_received(:allowed?).with(user, :read_group, group)
        end

        it 'lists the granted permissions of the applications on the next page', :aggregate_failures do
          get oauth_applications_path(authorized_page: 2)

          expect(Nokogiri::HTML(response.body).at_css("#application_#{newer_app.id}")).to be_nil
          expect(authorized_row(granular_app)).to have_testid('granular-scopes', text: group.full_path)
          expect(Ability).not_to have_received(:allowed?).with(user, :read_group, newer_group)
        end

        it 'lists the last page for a page number past the end', :aggregate_failures do
          get oauth_applications_path(authorized_page: '99999999999999999999')

          expect(response).to have_gitlab_http_status(:ok)
          expect(authorized_row(granular_app)).to have_testid('granular-scopes', text: group.full_path)
        end

        it 'keeps the authorized applications page in the links of the applications pager' do
          create(:oauth_application, owner: user)
          cursor = user.oauth_applications.keyset_paginate(per_page: 1).cursor_for_next_page

          get oauth_applications_path(cursor: cursor, authorized_page: 2)

          expect(Nokogiri::HTML(response.body).at_css('[data-testid="oauth-applications"] a[rel="prev"]')['href'])
            .to include('authorized_page=2')
        end

        it 'leaves the submitted application out of the pager links when the application is invalid',
          :aggregate_failures do
          post create_path, params: { authn_oauth_application: { name: '', redirect_uri: 'https://example.com/cb' } }

          links = Nokogiri::HTML(response.body).css('a[href*="authorized_page"]').pluck('href')

          expect(links).to be_present
          expect(links).not_to include(a_string_including('authn_oauth_application'))
        end
      end

      context 'when granular_oauth_tokens is disabled' do
        before do
          stub_feature_flags(granular_oauth_tokens: false)
        end

        it 'lists only the scopes', :aggregate_failures do
          get oauth_applications_path

          expect(authorized_row(granular_app)).to include('granular')
          expect(response.body).not_to have_testid('granular-scopes')
        end
      end

      context 'with several granular applications' do
        let_it_be(:other_project) { create(:project, :private, group: group) }

        before_all do
          add_granular_scope(grant, Authz::Boundary.for(project), :read_group)
        end

        def authorize_granular_app
          create(:oauth_application, :granular).tap do |app|
            create_grant(app, Authz::Boundary.for(group), :read_group).tap do |grant|
              add_granular_scope(grant, Authz::Boundary.for(other_project), :read_group)
              add_granular_scope(grant, Authz::Boundary.for(:user), :execute_mcp_tool)
            end
            create(:oauth_access_token, :granular, application: app, resource_owner: user)
          end
        end

        it 'lists every grant without queries per application', :aggregate_failures do
          # Warm up the caches a first request fills regardless of the applications
          get oauth_applications_path

          control = ActiveRecord::QueryRecorder.new { get oauth_applications_path }

          # Granted projects share one visibility query, but each distinct group runs its own policy check,
          # so the added grants reuse the same group
          apps = Array.new(2) { authorize_granular_app }

          expect { get oauth_applications_path }.to issue_same_number_of_queries_as(control).ignoring_cached_queries

          apps.each do |app|
            expect(authorized_row(app)).to have_testid('granular-scopes', text: other_project.full_path)
            expect(authorized_row(app)).to have_testid('granular-scopes', text: 'MCP tool: Execute')
          end
          expect(response.body).not_to have_testid('hidden-granular-scopes')
        end
      end
    end
  end

  describe 'organization maintenance mode enforcement' do
    let_it_be_with_reload(:organization) { create(:organization) }
    let_it_be(:user) { create(:user, organization: organization) }

    subject(:request) { get oauth_applications_path }

    it_behaves_like 'a controller request enforcing organization maintenance mode'
  end
end
