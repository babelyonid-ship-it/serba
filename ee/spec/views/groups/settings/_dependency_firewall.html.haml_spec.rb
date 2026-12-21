# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'groups/settings/_dependency_firewall.html.haml', feature_category: :dependency_firewall do
  let(:group) { build_stubbed(:group) }

  before do
    assign(:group, group)
    allow(group).to receive(:dependency_firewall_setting_available?).and_return(true)
  end

  subject(:render_partial) { render partial: 'groups/settings/dependency_firewall', locals: { expanded: false } }

  context 'when the dependency firewall setting is available' do
    it 'renders the settings block with its heading and toggle', :aggregate_failures do
      render_partial

      expect(rendered).to have_css('section#js-dependency-firewall-settings')
      expect(rendered).to have_text(s_('DependencyFirewall|Dependency firewall'))
      expect(rendered).to have_css('.js-setting-toggle')
    end

    it 'marks the feature as beta with the Pajamas experiment badge', :aggregate_failures do
      render_partial

      badge = Capybara.string(rendered).find('#js-dependency-firewall-settings .gl-badge', text: s_('BetaBadge|Beta'))

      expect(badge['data-toggle']).to eq('popover')
      expect(badge['data-title']).to eq(s_("BetaBadge|What's a beta?"))
    end

    it 'keeps the badge out of the heading, so selecting it does not toggle the section' do
      render_partial

      expect(rendered).to have_no_css('.js-settings-toggle .gl-badge')
    end
  end

  describe 'monitoring help under the toggle' do
    let(:toggle_help) { Capybara.string(rendered).find('.js-setting-toggle')['data-help'] }

    before do
      allow(view).to receive(:show_dependency_firewall_monitor_help?).with(group).and_return(show_help)
    end

    context 'when the monitoring help is shown' do
      let(:show_help) { true }

      it 'explains monitoring' do
        render_partial

        expect(toggle_help).to eq(
          s_('DependencyFirewall|When turned off, the dependency firewall stops blocking packages. ' \
            'It keeps checking them, so you can see what it would have caught.')
        )
      end
    end

    context 'when the monitoring help is hidden' do
      let(:show_help) { false }

      it 'shows no help' do
        render_partial

        expect(toggle_help).to be_nil
      end
    end
  end
end
