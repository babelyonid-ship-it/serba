# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'doorkeeper/device_authorization_grant/authorize', feature_category: :system_access do
  let_it_be(:user) { build_stubbed(:user) }

  before do
    assign(:application, application)
    assign(:scopes, 'mcp')
    allow(view).to receive(:current_user).and_return(user)
  end

  describe 'granular scope' do
    let(:application) { build_stubbed(:oauth_application, owner: user) }
    let(:description) { I18n.t('granular', scope: [:doorkeeper, :scope_desc]) }
    let(:user_scope) do
      build_stubbed(:granular_scope, access: :user, namespace: nil, permissions: ['execute_mcp_tool'])
    end

    before do
      assign(:scopes, Gitlab::Auth::GRANULAR_SCOPE.to_s)
    end

    it 'lists the declared set below the scope description', :aggregate_failures do
      assign(:granular_scopes, [user_scope])

      render

      expect(rendered).to have_text(description)
      expect(rendered).to have_testid('granular-scopes', text: 'MCP tool: Execute')
      expect(rendered).not_to have_testid('hidden-granular-scopes')
    end

    it 'counts the declared scopes the user cannot view and lists their permissions', :aggregate_failures do
      hidden_scope = build_stubbed(:granular_scope, access: :selected_memberships, namespace: build_stubbed(:group),
        permissions: ['read_member_role'])
      assign(:granular_scopes, [user_scope, hidden_scope, hidden_scope])
      allow(view).to receive(:granular_scopes_visible_to).and_return([user_scope])

      render

      expect(rendered).to have_testid('granular-scopes', text: 'MCP tool: Execute')
      expect(rendered).to have_testid('hidden-granular-scopes',
        text: format(ns_("OAuthApplication|Also declared on %{count} group or project you can't view.",
          "OAuthApplication|Also declared on %{count} groups or projects you can't view.", 2), count: 2))
      expect(rendered).to have_testid('hidden-granular-scopes', text: 'Member Role: Read')
      expect(rendered).to have_no_text(hidden_scope.namespace.full_path)
    end

    it 'shows only the scope description without a declared set', :aggregate_failures do
      render

      expect(rendered).to have_text(description)
      expect(rendered).not_to have_testid('granular-scopes')
    end
  end

  describe 'trust warning on GitLab.com', :saas do
    context 'when the application has no owner' do
      let(:application) { build_stubbed(:oauth_application, owner: nil) }

      it 'does not warn' do
        render

        expect(rendered).not_to include('Make sure you trust')
      end
    end

    context 'when the application was registered from a client metadata document' do
      let(:application) do
        build_stubbed(:oauth_application, owner: nil, cimd_url: 'https://client.example.com/oauth/client.json')
      end

      it 'warns' do
        render

        expect(rendered).to include('Make sure you trust')
      end

      it 'says an anonymous service added the application' do
        render

        expect(rendered).to include('An anonymous service added this OAuth application')
      end
    end
  end
end
