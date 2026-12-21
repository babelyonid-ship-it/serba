# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'shared/web_hooks/_delivery_logging_callout', feature_category: :webhooks do
  let(:user) { build_stubbed(:user) }
  let(:dismissed) { false }
  let(:default_logs_successful_deliveries) { true }
  let(:hook) { ProjectHook.new }

  before do
    stub_const('WebHooks::Hook::DEFAULT_LOG_SUCCESSFUL_DELIVERIES', default_logs_successful_deliveries)
    allow(view).to receive(:current_user).and_return(user)
    allow(user).to receive(:dismissed_callout?)
      .with(feature_name: Users::CalloutsHelper::WEB_HOOK_DELIVERY_LOGGING_CALLOUT, ignore_dismissal_earlier_than: nil)
      .and_return(dismissed)

    render partial: 'shared/web_hooks/delivery_logging_callout', locals: { hook: hook }
  end

  it 'renders a user-scoped dismissible callout' do
    expect(rendered).to have_dismissible_callout(feature_id: Users::CalloutsHelper::WEB_HOOK_DELIVERY_LOGGING_CALLOUT)
  end

  it 'links to the delivery logging section of the webhooks documentation' do
    expect(rendered).to have_link(
      _('Learn more'),
      href: help_page_path('user/project/integrations/webhooks.md',
        anchor: 'turn-delivery-logs-on-or-off-for-a-webhook')
    )
  end

  context 'when the page lists system hooks' do
    let(:hook) { SystemHook.new }

    it 'links to the delivery logging section of the system hooks documentation' do
      expect(rendered).to have_link(
        _('Learn more'),
        href: help_page_path('administration/system_hooks.md', anchor: 'delivery-logging')
      )
    end
  end

  context 'when successful deliveries are still logged by default' do
    it 'announces the date the default changes' do
      expect(rendered).to have_text(
        format(
          s_('Webhooks|GitLab will no longer maintain logs of successful webhook deliveries by default from %{date}'),
          date: 'December 17, 2026'
        )
      )
    end

    it 'tells the user to save the webhook to keep logging' do
      expect(rendered).to have_text(
        format(
          s_('Webhooks|To keep logging successful deliveries for a webhook, edit the webhook, ' \
            'make sure %{bold_start}Log successful deliveries%{bold_end} is selected, and save changes.'),
          bold_start: '', bold_end: ''
        )
      )
    end

    it 'bolds the setting name' do
      expect(rendered).to have_css('.gl-font-bold', text: s_('Webhooks|Log successful deliveries'))
    end
  end

  context 'when successful deliveries are no longer logged by default' do
    let(:default_logs_successful_deliveries) { false }

    it 'says logging is off' do
      expect(rendered).to have_text(s_('Webhooks|Successful webhook deliveries are not logged by default'))
    end

    it 'tells the user how to turn logging on' do
      expect(rendered).to have_text(
        format(
          s_('Webhooks|To log successful deliveries for a webhook, edit the webhook, ' \
            'select %{bold_start}Log successful deliveries%{bold_end}, and save changes.'),
          bold_start: '', bold_end: ''
        )
      )
    end

    it 'bolds the setting name' do
      expect(rendered).to have_css('.gl-font-bold', text: s_('Webhooks|Log successful deliveries'))
    end
  end

  context 'when the user has dismissed the callout' do
    let(:dismissed) { true }

    it 'renders nothing' do
      expect(rendered).to be_blank
    end
  end
end
