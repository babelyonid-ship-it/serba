# frozen_string_literal: true

require "spec_helper"

RSpec.describe Pajamas::AlertComponent, :aggregate_failures, feature_category: :design_system do
  context 'slots' do
    let_it_be(:body) { 'Alert body' }
    let_it_be(:actions) { 'Alert actions' }

    before do
      render_inline described_class.new do |c|
        c.with_body { body }
        c.with_actions { actions }
      end
    end

    it 'renders alert body' do
      expect(page).to have_content(body)
    end

    it 'renders actions' do
      expect(page).to have_content(actions)
    end
  end

  context 'with primary and secondary actions' do
    before do
      render_inline described_class.new do |c|
        c.with_primary_action(href: '/primary', button_options: { class: 'custom-class' }) { 'Primary' }
        c.with_secondary_action(href: '/secondary', target: '_blank') { 'Secondary' }
      end
    end

    it 'renders the primary action as a small confirm button' do
      expect(page).to have_css(
        '.gl-alert-actions a.btn-sm.btn-confirm.gl-alert-action.custom-class[href="/primary"]',
        text: 'Primary'
      )
      expect(page).to have_no_css('.gl-alert-actions a.btn-confirm-secondary')
    end

    it 'renders the secondary action as a small secondary default button' do
      expect(page).to have_css(
        '.gl-alert-actions a.btn-sm.btn-default.btn-default-secondary.gl-alert-action[href="/secondary"]',
        text: 'Secondary'
      )
      expect(page).to have_link('Secondary', href: '/secondary', target: '_blank')
    end

    it 'renders the primary action before the secondary action' do
      expect(page.all('.gl-alert-action').map { |button| button.text.strip }).to eq(%w[Primary Secondary])
    end
  end

  describe 'action slot combinations' do
    using RSpec::Parameterized::TableSyntax

    where(:primary, :secondary, :custom, :expected_actions) do
      true  | false | false | %w[Primary]
      false | true  | false | %w[Secondary]
      false | false | true  | %w[Custom]
      true  | true  | true  | %w[Primary Secondary Custom]
    end

    with_them do
      before do
        render_inline described_class.new do |c|
          c.with_primary_action(href: '/primary') { 'Primary' } if primary
          c.with_secondary_action(href: '/secondary') { 'Secondary' } if secondary
          c.with_actions { 'Custom' } if custom
        end
      end

      it 'renders the actions wrapper with the actions in order' do
        expect(page.find('.gl-alert-actions').text.split).to eq(expected_actions)
      end
    end
  end

  context 'with defaults' do
    before do
      render_inline described_class.new
    end

    it 'does not set a title' do
      expect(page).to have_no_css('.gl-alert-title')
      expect(page).to have_css('.gl-alert-icon-no-title')
    end

    it 'renders the default variant' do
      expect(page).to have_css('.gl-alert-info')
      expect(page).to have_css("[data-testid='information-o-icon']")
    end

    it 'renders a dismiss button' do
      expect(page).to have_css('.gl-dismiss-btn.js-close')
      expect(page).to have_css("[data-testid='close-icon']")
      expect(page).to have_no_css('.gl-alert-not-dismissible')
    end

    it 'does not render the actions wrapper' do
      expect(page).to have_no_css('.gl-alert-actions')
    end
  end

  describe 'title' do
    before do
      render_inline described_class.new(title: title)
    end

    context 'with non-empty string' do
      let(:title) { '_title_' }

      it 'sets the title' do
        expect(page).to have_css('.gl-alert-title')
        expect(page).to have_content(title)
        expect(page).to have_no_css('.gl-alert-icon-no-title')
      end
    end

    context 'with nil, empty or blank string' do
      where(:title) { [nil, '', '   '] }

      with_them do
        it 'does not set a title' do
          expect(page).to have_no_css('.gl-alert-title')
          expect(page).to have_css('.gl-alert-icon-no-title')
        end
      end
    end
  end

  context 'with custom options' do
    context 'with simple options' do
      before do
        render_inline described_class.new(
          alert_options: {
            class: '_alert_class_',
            data: {
              feature_id: '_feature_id_',
              dismiss_endpoint: '_dismiss_endpoint_'
            }
          }
        )
      end

      it 'sets the alert_class' do
        expect(page).to have_css('._alert_class_')
      end

      it 'sets the alert_data' do
        expect(page).to have_css('[data-feature-id="_feature_id_"][data-dismiss-endpoint="_dismiss_endpoint_"]')
      end
    end

    context 'with dismissible disabled' do
      before do
        render_inline described_class.new(dismissible: false)
      end

      it 'has the "not dismissible" class' do
        expect(page).to have_css('.gl-alert-not-dismissible')
      end

      it 'does not render the dismiss button' do
        expect(page).to have_no_css('.gl-dismiss-btn.js-close')
        expect(page).to have_no_css("[data-testid='close-icon']")
      end
    end

    context 'with dismissible content' do
      context 'with no custom options' do
        before do
          render_inline described_class.new
        end

        it 'does not have "not dismissible" class' do
          expect(page).to have_no_css('.gl-alert-not-dismissible')
        end

        it 'renders a dismiss button and data' do
          expect(page).to have_css('.gl-button.btn-sm.btn-icon.gl-button.gl-dismiss-btn.js-close')
          expect(page).to have_css("[data-testid='close-icon']")
          expect(page).to have_css('[aria-label="Dismiss"]')
        end
      end

      context 'with custom options' do
        before do
          render_inline described_class.new(
            close_button_options: {
              aria: {
                label: '_custom_aria_label_'
              },
              class: '_close_button_class_',
              data: {
                testid: '_close_button_testid_',
                "custom-attribute": '_custom_data_'
              }
            }
          )
        end

        it 'renders a dismiss button and data' do
          expect(page).to have_css('.gl-button.btn-sm.btn-icon.gl-dismiss-btn.js-close._close_button_class_')
          expect(page).to have_css("[data-testid='close-icon']")
          expect(page).to have_css('[data-testid="_close_button_testid_"]')
          expect(page).to have_css('[aria-label="Dismiss"]')
          expect(page).to have_css('[data-custom-attribute="_custom_data_"]')
        end
      end
    end

    context 'with setting variant type' do
      where(:variant) { [:warning, "success", :danger, "tip"] }

      before do
        render_inline described_class.new(variant: variant)
      end

      with_them do
        it 'renders the variant' do
          expect(page).to have_css(".gl-alert-#{variant}")
          expect(page).to have_css("[data-testid='#{described_class::VARIANT_ICONS[variant.to_sym]}-icon']")
        end
      end

      context "with unknown or nil variant" do
        where(:variant) { [:foo, nil] }

        with_them do
          it "adds the default variant class" do
            expect(page).to have_css(".gl-alert-info")
            expect(page).to have_css("[data-testid='information-o-icon']")
          end
        end
      end
    end
  end
end
