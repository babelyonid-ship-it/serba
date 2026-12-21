# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'User sees that an email integration cannot send emails', feature_category: :integrations do
  let_it_be_with_refind(:group) { create(:group) }
  let_it_be(:project) { create(:project, group: group) }
  let_it_be(:maintainer) { create(:user, maintainer_of: project) }

  before do
    sign_in(maintainer)
  end

  {
    'pipelines_email' => 'Pipeline status emails',
    'emails_on_push' => 'Emails on push'
  }.each do |integration, title|
    context "with the #{title} integration" do
      it 'shows no alert while email notifications are turned on', :aggregate_failures do
        visit edit_project_settings_integration_path(project, integration)

        expect(page).to have_css('h1', text: title)
        expect(page).to have_no_testid('emails-disabled-alert')
      end

      it 'names the group that turned off email notifications', :aggregate_failures do
        group.update!(emails_enabled: false)

        visit edit_project_settings_integration_path(project, integration)

        within_testid('emails-disabled-alert') do
          expect(page).to have_text('This integration cannot send emails')
          expect(page).to have_text(
            "Email notifications are turned off for the #{group.full_name} group. " \
              'Ask an owner of that group to turn them on.'
          )
          expect(page).to have_no_link('group settings')
        end
      end
    end
  end
end
