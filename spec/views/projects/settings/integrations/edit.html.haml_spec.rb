# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'projects/settings/integrations/edit', feature_category: :integrations do
  let(:project) { build_stubbed(:project) }
  let(:integration) { build_stubbed(:drone_ci_integration, project: project) }

  before do
    assign :project, project
    assign :integration, integration
  end

  it 'does not display recent events or delivery logging', :aggregate_failures do
    render

    expect(rendered).to have_no_text('Recent events')
    expect(rendered).to have_no_text(s_('Webhooks|Delivery logging'))
  end

  context 'when integration uses WebHooks' do
    let(:hook) { build_stubbed(:service_hook, integration: integration) }

    before do
      allow(integration).to receive(:service_hook).and_return(hook)
      assign(:web_hook_logs, [])
    end

    it 'displays recent events' do
      render

      expect(rendered).to have_text('Recent events')
    end

    it 'displays the delivery logging form with the default values', :aggregate_failures do
      render

      expect(rendered).to have_css(
        "form[action='#{delivery_logging_project_settings_integration_path(project, integration)}']"
      )
      expect(rendered).to have_checked_field(s_('Webhooks|Log successful deliveries'))
      expect(rendered).to have_checked_field(s_('Webhooks|Log failed deliveries'))
      expect(rendered).to have_text(
        s_('Integrations|These settings apply only to this project and are not inherited from default settings.')
      )
    end

    it 'submits the settings under the param key the controller permits', :aggregate_failures do
      render

      %w[log_successful_deliveries log_failed_deliveries].each do |name|
        expect(rendered).to have_css("input[type='checkbox'][name='hook[#{name}]'][value='1']")
        expect(rendered).to have_css("input[type='hidden'][name='hook[#{name}]'][value='0']", visible: :all)
      end
    end

    context 'when successful deliveries are not logged' do
      let(:hook) { build_stubbed(:service_hook, integration: integration, log_successful_deliveries: false) }

      it 'shows the setting' do
        render

        expect(rendered).to have_unchecked_field(s_('Webhooks|Log successful deliveries'))
      end
    end
  end
end
