# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'admin/application_settings/security_and_compliance.html.haml', feature_category: :software_composition_analysis do
  using RSpec::Parameterized::TableSyntax

  let_it_be(:user) { build_stubbed(:admin) }
  let(:app_settings) { build(:application_setting) }

  subject { rendered }

  before do
    assign(:application_setting, app_settings)
    allow(view).to receive(:current_user).and_return(user)
    allow(app_settings).to receive(:ai_audit_events_streaming_enabled).and_return(true)

    stub_licensed_features(secret_push_protection: feature_available)
  end

  shared_examples 'renders secret push protection setting' do
    it 'renders the secret detection settings section' do
      render

      expect(rendered).to have_css('[data-testid="admin-secret-detection-settings"]')
    end
  end

  shared_examples 'does not render secret push protection setting' do
    it 'does not render the secret detection settings section' do
      render

      expect(rendered).to have_no_css('[data-testid="admin-secret-detection-settings"]')
    end
  end

  describe 'feature available' do
    let(:feature_available) { true }

    it_behaves_like 'renders secret push protection setting'
  end

  describe 'feature not available' do
    let(:feature_available) { false }

    it_behaves_like 'does not render secret push protection setting'
  end

  describe 'VAC projects section' do
    let(:feature_available) { false }

    context 'when instance is GitLab Dedicated' do
      before do
        app_settings.gitlab_dedicated_instance = true
        stub_application_setting(gitlab_dedicated_instance: true)
      end

      it 'renders the VAC projects section' do
        render

        expect(rendered).to have_css('[data-testid="admin-vac-projects-settings"]')
        expect(rendered).to have_content('VAC')
      end
    end

    context 'when instance is not GitLab Dedicated' do
      before do
        app_settings.gitlab_dedicated_instance = false
        stub_application_setting(gitlab_dedicated_instance: false)
      end

      it 'does not render the VAC projects section' do
        render

        expect(rendered).to have_no_css('[data-testid="admin-vac-projects-settings"]')
        expect(rendered).to have_no_content('VAC projects')
      end
    end
  end

  describe 'dependency firewall section', feature_category: :dependency_firewall do
    let(:feature_available) { false }

    context 'when the setting is available' do
      before do
        stub_licensed_features(dependency_firewall: true)
      end

      it 'renders the dependency firewall section' do
        render

        expect(rendered).to have_css('[data-testid="admin-dependency-firewall-settings"]')
      end

      it 'marks the feature as beta with the Pajamas experiment badge', :aggregate_failures do
        render

        badge = Capybara.string(rendered).find('[data-testid="admin-dependency-firewall-settings"] .gl-badge',
          text: s_('BetaBadge|Beta'))

        expect(badge['data-toggle']).to eq('popover')
        expect(badge['data-title']).to eq(s_("BetaBadge|What's a beta?"))
      end

      it 'keeps the badge out of the heading, so selecting it does not toggle the section' do
        render

        expect(rendered).to have_no_css(
          '[data-testid="admin-dependency-firewall-settings"] .js-settings-toggle .gl-badge'
        )
      end
    end

    context 'when the setting is unavailable' do
      before do
        stub_licensed_features(dependency_firewall: false)
      end

      it 'does not render the dependency firewall section' do
        render

        expect(rendered).to have_no_css('[data-testid="admin-dependency-firewall-settings"]')
      end
    end
  end

  describe 'license compliance and merge request security reports sections' do
    let(:feature_available) { false }

    where(:license_scanning, :dependency_firewall, :security_dashboard, :license_compliance, :mr_reports) do
      true  | true  | true  | true  | true
      false | true  | false | true  | false
      true  | false | false | true  | false
      false | false | true  | false | true
    end

    with_them do
      before do
        stub_licensed_features(
          license_scanning: license_scanning,
          dependency_firewall: dependency_firewall,
          security_dashboard: security_dashboard
        )
      end

      it 'renders only the sections the license and the dependency firewall allow', :aggregate_failures do
        render

        page = Capybara.string(rendered)

        expect(page.has_css?('[data-testid="admin-license-compliance-settings"]')).to eq(license_compliance)
        expect(page.has_css?('[data-testid="admin-security-mr-reports-settings"]')).to eq(mr_reports)
        expect(page.has_css?('[data-testid="admin-dependency-firewall-settings"]')).to eq(dependency_firewall)
      end
    end

    context 'when only the dependency firewall is licensed and its access flag is disabled' do
      before do
        stub_licensed_features(license_scanning: false, dependency_firewall: true)
        stub_feature_flags(dependency_firewall_access: false)
      end

      it 'does not render the license compliance section' do
        render

        expect(rendered).to have_no_css('[data-testid="admin-license-compliance-settings"]')
      end
    end
  end

  describe 'page load tracking' do
    let(:feature_available) { false }
    let(:page_load_tracking) do
      '[data-event-tracking-load]' \
        '[data-event-tracking="view_admin_application_settings_security_and_compliance_pageload"]'
    end

    where(:license_scanning, :dependency_firewall, :security_dashboard) do
      true  | true  | true
      false | true  | false
      true  | false | false
      false | false | true
    end

    with_them do
      before do
        stub_licensed_features(
          license_scanning: license_scanning,
          dependency_firewall: dependency_firewall,
          security_dashboard: security_dashboard
        )
      end

      it 'tracks the page load once' do
        render

        expect(rendered).to have_css(page_load_tracking, count: 1)
      end
    end

    context 'when the license compliance section is hidden' do
      before do
        stub_licensed_features(license_scanning: false, dependency_firewall: true)
        stub_feature_flags(dependency_firewall_access: false)
      end

      it 'still tracks the page load' do
        render

        expect(rendered).to have_css(page_load_tracking, count: 1)
      end
    end

    context 'when PIPL compliance is available' do
      before do
        stub_licensed_features(license_scanning: true)
        stub_saas_features(pipl_compliance: true)
      end

      it 'renders the PIPL section and tracks the page load once', :aggregate_failures do
        render

        expect(rendered).to have_css('[data-testid="admin-license-compliance-settings"]')
        expect(rendered).to have_css('[data-testid="admin-enforce-pipl-compliance-settings"]')
        expect(rendered).to have_css(page_load_tracking, count: 1)
      end
    end
  end

  describe 'AI Governance section', feature_category: :ai_governance do
    let(:feature_available) { false }

    it 'renders the section with the billing alert and the settings app', :aggregate_failures do
      render

      expect(rendered).to have_css('[data-testid="admin-ai-governance-settings"]')
      expect(rendered).to have_css('[data-testid="ai-governance-billing-alert"]',
        text: 'AI Governance is free during public beta.')
      expect(rendered).to have_css(
        '#js-ai-governance-settings[data-param-key="application_setting"][data-lock-label="Enforce for all groups"]'
      )
      expect(rendered).to have_css('#js-ai-governance-settings[data-ai-audit-events-streaming-enabled="true"]')
    end

    context 'when the ai_governance_settings_page feature flag is disabled' do
      before do
        stub_feature_flags(ai_governance_settings_page: false)
      end

      it 'does not render the section' do
        render

        expect(rendered).to have_no_css('[data-testid="admin-ai-governance-settings"]')
      end
    end
  end
end
