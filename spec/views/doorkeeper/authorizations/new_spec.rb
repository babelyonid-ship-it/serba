# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'doorkeeper/authorizations/new', feature_category: :system_access do
  include Devise::Test::ControllerHelpers

  let_it_be(:user) { build_stubbed(:user) }
  let_it_be(:application) { build_stubbed(:oauth_application, owner: user) }

  let(:pre_auth) do
    client = instance_double(Doorkeeper::OAuth::Client, name: 'Test App', uid: 'test-uid')
    allow(client).to receive(:application).and_return(application)
    instance_double(
      Doorkeeper::OAuth::PreAuthorization,
      client: client,
      redirect_uri: 'http://example.com/callback',
      state: 'test-state',
      response_type: 'code',
      scope: 'read_user',
      nonce: 'test-nonce',
      code_challenge: nil,
      code_challenge_method: nil,
      scopes: []
    )
  end

  before do
    assign(:pre_auth, pre_auth)
    allow(view).to receive_messages(
      current_user: user,
      brand_title: 'GitLab',
      content_security_policy_nonce: 'test-nonce'
    )
  end

  describe 'trust warning on GitLab.com', :saas do
    context 'when the application has no owner' do
      let_it_be(:application) { build_stubbed(:oauth_application, owner: nil) }

      it 'does not warn' do
        render

        expect(rendered).not_to include('Make sure you trust')
      end
    end

    context 'when the application was registered from a client metadata document' do
      let_it_be(:application) do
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

  describe 'granular scope' do
    let(:description) { I18n.t('granular', scope: [:doorkeeper, :scope_desc]) }
    let(:user_scope) do
      build_stubbed(:granular_scope, access: :user, namespace: nil, permissions: ['execute_mcp_tool'])
    end

    before do
      allow(pre_auth).to receive(:scopes).and_return([Gitlab::Auth::GRANULAR_SCOPE.to_s])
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

  describe 'OAuth application creation time display' do
    context 'when application was created recently' do
      it 'displays correct time ago text without date conversion issue' do
        # Stub application to have been created 2 hours ago
        allow(application).to receive(:created_at).and_return(2.hours.ago)

        render

        # With the fix, time_ago_in_words(created_at) should show accurate time
        # Expected: should show "about 2 hours ago"
        # Bug was: time_ago_in_words(created_at.to_date) showed much longer time

        expect(rendered).to include('about 2 hours ago')
      end
    end

    context 'when application was created 30 minutes ago' do
      it 'displays correct time ago text' do
        # Stub application to have been created 30 minutes ago
        allow(application).to receive(:created_at).and_return(30.minutes.ago)

        render

        # Should show "about 1 hour ago" or "30 minutes ago", not many hours
        expect(rendered).to match(/(?:about 1 hour ago|30 minutes ago)/)
      end
    end

    context 'when application was created 1 hour ago' do
      it 'displays correct time ago text for 1 hour' do
        # Stub application to have been created 1 hour ago
        allow(application).to receive(:created_at).and_return(1.hour.ago)

        render

        expect(rendered).to include('about 1 hour ago')
      end
    end

    context 'when application was created yesterday' do
      it 'displays correct time ago text for older applications' do
        # Stub application to have been created 1 day ago
        allow(application).to receive(:created_at).and_return(1.day.ago)

        render

        expect(rendered).to include('1 day ago')
      end
    end

    context 'when application was created at a specific time today' do
      it 'calculates time difference from actual creation time, not beginning of day' do
        # This test specifically addresses the bug where .to_date was used
        # If created at 2:00 PM today, it should calculate from 2:00 PM, not 00:00:00

        creation_time = Time.current.beginning_of_day + 14.hours # 2:00 PM today
        current_time = Time.current.beginning_of_day + 16.hours  # 4:00 PM today

        travel_to current_time do
          # Stub application to have been created at 2:00 PM
          allow(application).to receive(:created_at).and_return(creation_time)
          render

          # Should show "about 2 hours ago", not "about 16 hours ago"
          expect(rendered).to include('about 2 hours ago')
        end
      end
    end
  end
end
