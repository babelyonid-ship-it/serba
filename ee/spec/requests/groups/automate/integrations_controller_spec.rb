# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Groups::Automate::IntegrationsController, feature_category: :ai_governance do
  let_it_be(:group) { create(:group) }
  let_it_be(:subgroup) { create(:group, parent: group) }
  let_it_be(:owner) { create(:user, owner_of: group) }
  let_it_be(:maintainer) { create(:user, maintainer_of: group) }
  let_it_be(:developer) { create(:user, developer_of: group) }
  let_it_be(:non_member) { create(:user) }
  let_it_be(:auditor) { create(:user, :auditor) }
  let_it_be(:admin) { create(:admin) }

  let(:user) { owner }

  subject(:get_index) { get group_automate_integrations_path(group) }

  before do
    stub_licensed_features(group_level_compliance_dashboard: true)
    sign_in(user)
  end

  def current_sidebar_item_ids
    sidebar = Nokogiri::HTML(response.body).at_css('.js-super-sidebar')
    menus = Gitlab::Json::SafeParser.parse(sidebar['data-sidebar'])['current_menu_items']

    menus.flat_map { |menu| menu.fetch('items', []) }.select { |item| item['is_active'] }.pluck('id')
  end

  describe 'GET index' do
    using RSpec::Parameterized::TableSyntax

    it 'marks AI > Integrations, not Settings > Integrations, as the current page', :aggregate_failures do
      get_index

      expect(current_sidebar_item_ids).to include('ai_integrations')
      expect(current_sidebar_item_ids).not_to include('integrations')
    end

    it 'renders the integrations page for a group owner', :aggregate_failures do
      get_index

      expect(response).to have_gitlab_http_status(:ok)
      expect(response.body).to have_css('#js-ai-integrations[data-can-manage="true"]')
      expect(response.body).to have_css(
        "#js-ai-integrations[data-key-page-path='#{group_automate_integrations_anthropic_compliance_path(group)}']"
      )
    end

    it 'tells the page that both integrations are available, with the Claude paths', :aggregate_failures do
      get_index

      expect(response.body).to have_css(
        '#js-ai-integrations[data-compliance-api-available="true"][data-claude-available="true"]'
      )
      expect(response.body).to have_css('#js-ai-integrations[data-claude-can-manage="true"]')
      expect(response.body).to have_css(
        "#js-ai-integrations[data-claude-setup-path='#{group_automate_integrations_claude_setup_path(group)}']"
      )
      expect(response.body).to have_css(
        "#js-ai-integrations[data-claude-edit-path='#{group_automate_integrations_claude_edit_path(group)}']"
      )
      expect(response.body).to have_css(
        "#js-ai-integrations[data-claude-users-path='" \
          "#{group_automate_integrations_claude_path(group, tab: 'connected-users')}']"
      )
    end

    context 'when the user can read the audit log' do
      before do
        stub_licensed_features(group_level_compliance_dashboard: true)
      end

      it 'links View log to the audit log tab' do
        get_index

        audit_log_path = group_automate_governance_path(group, tab: 'agent-artifacts')

        expect(response.body).to have_css("#js-ai-integrations[data-audit-events-path='#{audit_log_path}']")
      end
    end

    context 'when the group is not licensed for the compliance dashboard' do
      before do
        stub_licensed_features(group_level_compliance_dashboard: false)
      end

      it 'renders the page with only the Claude integration and no audit log path', :aggregate_failures do
        get_index

        expect(response).to have_gitlab_http_status(:ok)
        expect(response.body).to have_css(
          '#js-ai-integrations[data-compliance-api-available="false"][data-claude-available="true"]'
        )
        expect(response.body).to have_css('#js-ai-integrations[data-audit-events-path=""]')
      end

      context 'when the ai_claude_integration_ui feature flag is disabled' do
        before do
          stub_feature_flags(ai_claude_integration_ui: false)
        end

        it 'returns not found' do
          get_index

          expect(response).to have_gitlab_http_status(:not_found)
        end
      end
    end

    context 'when the user can read but not manage the integration' do
      let(:user) { auditor }

      it 'renders only the Compliance API integration, without management', :aggregate_failures do
        get_index

        expect(response).to have_gitlab_http_status(:ok)
        expect(response.body).to have_css('#js-ai-integrations[data-can-manage="false"]')
        expect(response.body).to have_css(
          '#js-ai-integrations[data-compliance-api-available="true"][data-claude-available="false"]'
        )
        expect(response.body).to have_css('#js-ai-integrations[data-claude-can-manage="false"]')
      end
    end

    context 'when the group is archived' do
      before do
        Group.find(group.id).namespace_settings.update!(archived: true)
      end

      it 'renders the page without management', :aggregate_failures do
        get_index

        expect(response).to have_gitlab_http_status(:ok)
        expect(response.body).to have_css('#js-ai-integrations[data-can-manage="false"]')
        expect(response.body).to have_css(
          '#js-ai-integrations[data-claude-available="true"][data-claude-can-manage="false"]'
        )
      end
    end

    context 'when the user cannot read the integration' do
      where(:role) { [:maintainer, :developer, :non_member] }

      with_them do
        let(:user) { public_send(role) }

        it 'returns not found' do
          get_index

          expect(response).to have_gitlab_http_status(:not_found)
        end
      end
    end

    context 'when the user is signed out' do
      before do
        sign_out(user)
      end

      it 'does not render the page of a public group', :aggregate_failures do
        get_index

        expect(group).to be_public
        expect(response).to have_gitlab_http_status(:not_found)
      end
    end

    context 'when the user is an admin who is not a member' do
      let(:user) { admin }

      it 'returns not found' do
        get_index

        expect(response).to have_gitlab_http_status(:not_found)
      end

      context 'when admin mode is enabled', :enable_admin_mode do
        it 'renders the page' do
          get_index

          expect(response).to have_gitlab_http_status(:ok)
        end
      end
    end

    context 'when the claude_code_compliance_api_ingestion feature flag is disabled' do
      before do
        stub_feature_flags(claude_code_compliance_api_ingestion: false)
      end

      it 'renders the page with only the Claude integration, under AI > Integrations', :aggregate_failures do
        get_index

        expect(response).to have_gitlab_http_status(:ok)
        expect(response.body).to have_css(
          '#js-ai-integrations[data-compliance-api-available="false"][data-claude-available="true"]'
        )
        expect(current_sidebar_item_ids).to include('ai_integrations')
      end

      context 'when the user cannot read the Claude integration' do
        let(:user) { developer }

        it 'returns not found' do
          get_index

          expect(response).to have_gitlab_http_status(:not_found)
        end
      end
    end

    context 'when the ai_connector_management feature flag is disabled' do
      before do
        stub_feature_flags(ai_connector_management: false)
      end

      it 'renders the page with only the Compliance API integration', :aggregate_failures do
        get_index

        expect(response).to have_gitlab_http_status(:ok)
        expect(response.body).to have_css(
          '#js-ai-integrations[data-compliance-api-available="true"][data-claude-available="false"]'
        )
      end
    end

    context 'when the ai_claude_integration_ui feature flag is disabled' do
      before do
        stub_feature_flags(ai_claude_integration_ui: false)
      end

      it 'renders the page with only the Compliance API integration', :aggregate_failures do
        get_index

        expect(response).to have_gitlab_http_status(:ok)
        expect(response.body).to have_css(
          '#js-ai-integrations[data-compliance-api-available="true"][data-claude-available="false"]'
        )
      end
    end

    context 'when both feature flags are disabled' do
      before do
        stub_feature_flags(claude_code_compliance_api_ingestion: false, ai_claude_integration_ui: false)
      end

      it 'returns not found' do
        get_index

        expect(response).to have_gitlab_http_status(:not_found)
      end
    end

    context 'when the group is a subgroup' do
      it 'returns not found' do
        get group_automate_integrations_path(subgroup)

        expect(response).to have_gitlab_http_status(:not_found)
      end
    end
  end

  describe 'GET settings integrations' do
    it 'marks Settings > Integrations, not AI > Integrations, as the current page', :aggregate_failures do
      get group_settings_integrations_path(group)

      expect(response).to have_gitlab_http_status(:ok)
      expect(current_sidebar_item_ids).to include('integrations')
      expect(current_sidebar_item_ids).not_to include('ai_integrations')
    end
  end

  describe 'GET anthropic_compliance' do
    subject(:get_key_page) { get group_automate_integrations_anthropic_compliance_path(group) }

    it 'marks AI > Integrations, not Settings > Integrations, as the current page', :aggregate_failures do
      get_key_page

      expect(current_sidebar_item_ids).to include('ai_integrations')
      expect(current_sidebar_item_ids).not_to include('integrations')
    end

    it 'renders the key page for a group owner', :aggregate_failures do
      get_key_page

      expect(response).to have_gitlab_http_status(:ok)
      expect(response.body).to have_css(
        "#js-anthropic-compliance-key[data-integrations-path='#{group_automate_integrations_path(group)}']"
      )
    end

    context 'when the group is not licensed for the compliance dashboard' do
      before do
        stub_licensed_features(group_level_compliance_dashboard: false)
      end

      it 'returns not found' do
        get_key_page

        expect(response).to have_gitlab_http_status(:not_found)
      end
    end

    context 'when the user can read but not manage the integration' do
      let(:user) { auditor }

      it 'returns not found' do
        get_key_page

        expect(response).to have_gitlab_http_status(:not_found)
      end
    end

    context 'when the group is archived' do
      before do
        Group.find(group.id).namespace_settings.update!(archived: true)
      end

      it 'returns not found' do
        get_key_page

        expect(response).to have_gitlab_http_status(:not_found)
      end
    end

    context 'when the user cannot read the integration' do
      let(:user) { developer }

      it 'returns not found' do
        get_key_page

        expect(response).to have_gitlab_http_status(:not_found)
      end
    end

    context 'when the user can read the Claude integration but not the Compliance API integration' do
      before do
        stub_ability(user, group, read_anthropic_compliance_integration: false)
      end

      it 'returns not found' do
        get_key_page

        expect(response).to have_gitlab_http_status(:not_found)
      end

      it 'still renders the integrations page, with only the Claude integration', :aggregate_failures do
        get group_automate_integrations_path(group)

        expect(response).to have_gitlab_http_status(:ok)
        expect(response.body).to have_css(
          '#js-ai-integrations[data-compliance-api-available="false"][data-claude-available="true"]'
        )
      end
    end

    context 'when the claude_code_compliance_api_ingestion feature flag is disabled' do
      before do
        stub_feature_flags(claude_code_compliance_api_ingestion: false)
      end

      it 'returns not found' do
        get_key_page

        expect(response).to have_gitlab_http_status(:not_found)
      end
    end

    context 'when the group is a subgroup' do
      it 'returns not found' do
        get group_automate_integrations_anthropic_compliance_path(subgroup)

        expect(response).to have_gitlab_http_status(:not_found)
      end
    end
  end

  describe 'Claude pages' do
    using RSpec::Parameterized::TableSyntax

    let_it_be(:scheduled_group) { create(:group, :deletion_scheduled, owners: owner) }

    where(:route, :title, :changes_settings) do
      :group_automate_integrations_claude_path       | s_('AiGovernance|Claude')             | false
      :group_automate_integrations_claude_setup_path | s_('AiGovernance|Set up Claude')      | true
      :group_automate_integrations_claude_edit_path  | s_('AiGovernance|Edit configuration') | true
    end

    with_them do
      subject(:get_page) { get public_send(route, group) }

      let(:read_only_status) { changes_settings ? :not_found : :ok }

      it 'renders the page for a group owner, under AI > Integrations', :aggregate_failures do
        get_page

        expect(response).to have_gitlab_http_status(:ok)
        expect(response.body).to have_title(/\A#{title} · /)
        expect(current_sidebar_item_ids).to include('ai_integrations')
      end

      context 'when the claude_code_compliance_api_ingestion feature flag is disabled' do
        before do
          stub_feature_flags(claude_code_compliance_api_ingestion: false)
        end

        it 'renders the page' do
          get_page

          expect(response).to have_gitlab_http_status(:ok)
        end
      end

      context 'when the group is archived' do
        before do
          Group.find(group.id).namespace_settings.update!(archived: true)
        end

        it 'renders only the page that changes nothing' do
          get_page

          expect(response).to have_gitlab_http_status(read_only_status)
        end
      end

      context 'when the group is scheduled for deletion' do
        it 'renders only the page that changes nothing' do
          get public_send(route, scheduled_group)

          expect(response).to have_gitlab_http_status(read_only_status)
        end
      end

      context 'when the user cannot read the integration' do
        where(:role) { [:maintainer, :developer, :non_member, :auditor] }

        with_them do
          let(:user) { public_send(role) }

          it 'returns not found' do
            get_page

            expect(response).to have_gitlab_http_status(:not_found)
          end
        end
      end

      context 'when the user is an admin who is not a member' do
        let(:user) { admin }

        it 'returns not found' do
          get_page

          expect(response).to have_gitlab_http_status(:not_found)
        end

        context 'when admin mode is enabled', :enable_admin_mode do
          it 'renders the page' do
            get_page

            expect(response).to have_gitlab_http_status(:ok)
          end
        end
      end

      context 'when the user is signed out' do
        before do
          sign_out(user)
        end

        it 'does not render the page' do
          get_page

          expect(response).to have_gitlab_http_status(:not_found)
        end
      end

      context 'when the ai_connector_management feature flag is disabled' do
        before do
          stub_feature_flags(ai_connector_management: false)
        end

        it 'returns not found' do
          get_page

          expect(response).to have_gitlab_http_status(:not_found)
        end
      end

      context 'when the ai_claude_integration_ui feature flag is disabled' do
        before do
          stub_feature_flags(ai_claude_integration_ui: false)
        end

        it 'returns not found' do
          get_page

          expect(response).to have_gitlab_http_status(:not_found)
        end
      end

      context 'when the group is a subgroup' do
        it 'returns not found' do
          get public_send(route, subgroup)

          expect(response).to have_gitlab_http_status(:not_found)
        end
      end
    end

    describe 'the edit page, which is still blank' do
      it 'renders the page heading' do
        get group_automate_integrations_claude_edit_path(group)

        expect(response.body).to have_css('h1', text: s_('AiGovernance|Edit configuration'))
      end
    end

    describe 'GET claude_setup' do
      let(:setup_page) { Nokogiri::HTML(response.body).at_css('#js-ai-claude-setup') }
      let(:integrations_path) { group_automate_integrations_path(group) }
      let(:claude_path) { group_automate_integrations_claude_path(group) }

      it 'gives the page the group and its two destinations, and nothing else', :aggregate_failures do
        get group_automate_integrations_claude_setup_path(group)

        expect(setup_page.attributes.keys).to contain_exactly(
          'id', 'data-group-full-path', 'data-return-path', 'data-claude-path'
        )
        expect(setup_page['data-group-full-path']).to eq(group.full_path)
        expect(setup_page['data-return-path']).to eq(integrations_path)
        expect(setup_page['data-claude-path']).to eq(claude_path)
      end

      it 'leaves the page heading to the frontend' do
        get group_automate_integrations_claude_setup_path(group)

        expect(response.body).to have_no_css('h1')
      end

      it 'links the breadcrumb back to the integrations' do
        get group_automate_integrations_claude_setup_path(group)

        breadcrumbs_json = Nokogiri::HTML(response.body).at_css('#js-vue-page-breadcrumbs')['data-breadcrumbs-json']

        expect(Gitlab::Json::SafeParser.parse(breadcrumbs_json).last(2)).to match([
          a_hash_including('text' => s_('AiGovernance|Integrations'), 'href' => integrations_path),
          a_hash_including('text' => s_('AiGovernance|Set up Claude'))
        ])
      end

      context 'when the user came from the Claude page' do
        it 'returns to the Claude page' do
          get group_automate_integrations_claude_setup_path(group, from: 'claude')

          expect(setup_page['data-return-path']).to eq(claude_path)
        end
      end

      context 'when the request names another origin' do
        where(:from) do
          ['', 'Claude', 'claude ', 'https://example.com', '//example.com', ['claude'], { 'a' => 'claude' }]
        end

        with_them do
          it 'returns to the integrations page', :aggregate_failures do
            get group_automate_integrations_claude_setup_path(group, from: from)

            expect(response).to have_gitlab_http_status(:ok)
            expect(setup_page['data-return-path']).to eq(integrations_path)
            expect(setup_page['data-claude-path']).to eq(claude_path)
          end
        end
      end
    end

    describe 'GET claude' do
      let(:claude_page) { Nokogiri::HTML(response.body).at_css('#js-ai-claude-integration') }

      subject(:get_claude) { get group_automate_integrations_claude_path(group) }

      it 'gives the page the group, the paths and the right to manage, and nothing else', :aggregate_failures do
        get_claude

        expect(claude_page.attributes.keys).to contain_exactly(
          'id', 'data-group-full-path', 'data-can-manage', 'data-setup-path', 'data-edit-path'
        )
        expect(claude_page['data-group-full-path']).to eq(group.full_path)
        expect(claude_page['data-can-manage']).to eq('true')
        expect(claude_page['data-setup-path'])
          .to eq(group_automate_integrations_claude_setup_path(group, from: 'claude'))
        expect(claude_page['data-edit-path']).to eq(group_automate_integrations_claude_edit_path(group))
      end

      it 'leaves the page heading to the frontend' do
        get_claude

        expect(response.body).to have_no_css('h1')
      end

      it 'links the breadcrumb back to the integrations' do
        get_claude

        breadcrumbs_json = Nokogiri::HTML(response.body).at_css('#js-vue-page-breadcrumbs')['data-breadcrumbs-json']

        expect(Gitlab::Json::SafeParser.parse(breadcrumbs_json).last(2)).to match([
          a_hash_including(
            'text' => s_('AiGovernance|Integrations'),
            'href' => group_automate_integrations_path(group)
          ),
          a_hash_including('text' => s_('AiGovernance|Claude'))
        ])
      end

      context 'when the group is archived' do
        before do
          Group.find(group.id).namespace_settings.update!(archived: true)
        end

        it 'renders the page without management' do
          get_claude

          expect(claude_page['data-can-manage']).to eq('false')
        end
      end

      context 'when the group is scheduled for deletion' do
        it 'renders the page without management' do
          get group_automate_integrations_claude_path(scheduled_group)

          expect(claude_page['data-can-manage']).to eq('false')
        end
      end

      context 'when the feature flags are enabled for another group only' do
        let_it_be(:other_group) { create(:group, owners: owner) }

        before do
          stub_feature_flags(ai_claude_integration_ui: other_group, ai_connector_management: other_group)
        end

        it 'returns not found for this group and renders the page for the other', :aggregate_failures do
          get_claude

          expect(response).to have_gitlab_http_status(:not_found)

          get group_automate_integrations_claude_path(other_group)

          expect(response).to have_gitlab_http_status(:ok)
        end
      end
    end
  end
end
