# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'User activates issue tracker', :js, feature_category: :team_planning do
  include_context 'project integration activation'

  let(:url) { 'http://tracker.example.com' }

  def fill_form(skipped_fields: [])
    {
      'service-project_url' => url,
      'service-issues_url' => "#{url}/:id",
      'service-new_issue_url' => url
    }.except(*skipped_fields).each do |field, value|
      fill_in field, with: value
    end
  end

  def click_successful_test_then_save_integration
    click_test_then_save_integration(expect_test_to_fail: false)
  end

  shared_examples 'external issue tracker activation' do |tracker:, skipped_fields: [], save_with: :click_successful_test_then_save_integration|
    describe 'user sets and activates the integration' do
      context 'when the connection test succeeds' do
        before do
          stub_request(:head, url).to_return(headers: { 'Content-Type' => 'application/json' })

          visit_project_integration(tracker)
          fill_form(skipped_fields: skipped_fields)
          public_send(save_with)
        end

        it 'activates the integration' do
          expect(page).to have_text("#{tracker} settings saved and active.")
          expect(page).to have_current_path(edit_project_settings_integration_path(project, tracker.parameterize(separator: '_')), ignore_query: true)
        end

        it 'shows the link in the menu' do
          within_testid('super-sidebar') do
            click_button 'Plan'
            expect(page).to have_link(tracker, href: url)
          end
        end
      end
    end

    describe 'user disables the integration' do
      before do
        visit_project_integration(tracker)
        click_active_checkbox
        fill_form(skipped_fields: skipped_fields)

        click_button('Save changes')
      end

      it 'saves but does not activate the integration' do
        expect(page).to have_text("#{tracker} settings saved, but not active.")
        expect(page).to have_current_path(edit_project_settings_integration_path(project, tracker.parameterize(separator: '_')), ignore_query: true)
      end

      it 'does not show the external tracker link in the menu' do
        within_testid('super-sidebar') do
          click_button 'Plan'
          expect(page).to have_no_link(tracker, href: url)
        end
      end
    end
  end

  it_behaves_like 'external issue tracker activation', tracker: 'Redmine'
  it_behaves_like 'external issue tracker activation', tracker: 'YouTrack', skipped_fields: %w[service-new_issue_url]
  it_behaves_like 'external issue tracker activation', tracker: 'Bugzilla'
  it_behaves_like 'external issue tracker activation', tracker: 'Custom issue tracker'
  it_behaves_like 'external issue tracker activation', tracker: 'EWM', save_with: :click_save_integration
  it_behaves_like 'external issue tracker activation', tracker: 'ClickUp', skipped_fields: %w[service-new_issue_url]
  it_behaves_like 'external issue tracker activation', tracker: 'Phorge', skipped_fields: %w[service-new_issue_url]
end
