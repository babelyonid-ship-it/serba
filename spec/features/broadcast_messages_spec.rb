# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Broadcast Messages', feature_category: :notifications do
  let_it_be(:user) { create(:user) }
  let(:path) { explore_projects_path }
  let(:sign_in_user) { ->(user) { gitlab_sign_in(user) } }

  shared_examples 'a Broadcast Messages' do |type|
    it 'shows broadcast message' do
      sign_in(user)

      visit path

      expect(page).to have_text 'SampleMessage'
    end

    it 'renders styled links' do
      create(:broadcast_message, type, message: "<a href='gitlab.com' style='color: purple'>click me</a>")

      sign_in(user)

      visit path

      expected_html = "<p><a href=\"gitlab.com\" style=\"color: purple\">click me</a></p>"
      expect(page.body).to include(expected_html)
    end
  end

  shared_examples 'a dismissible Broadcast Messages', :with_current_organization do
    it 'hides broadcast message after dismiss', :js do
      sign_in(user)

      visit path

      expect_to_be_on_explore_projects_page

      within('body.page-initialised') do
        find(".js-dismiss-current-broadcast-notification[data-id='#{broadcast_message.id}']").click
      end

      expect_message_dismissed
    end

    it 'broadcast message is still hidden after refresh', :js do
      sign_in(user)

      visit path

      expect_to_be_on_explore_projects_page

      within('body.page-initialised') do
        find(".js-dismiss-current-broadcast-notification[data-id='#{broadcast_message.id}']").click
      end

      expect_message_dismissed

      visit path

      expect_message_dismissed
    end

    it 'broadcast message is still hidden after logout and log back in', :js do
      sign_in_user.call(user)

      visit path

      expect_to_be_on_explore_projects_page

      within('body.page-initialised') do
        find(".js-dismiss-current-broadcast-notification[data-id='#{broadcast_message.id}']").click
      end

      expect_message_dismissed

      # Sign-in restores dismissals from the database, which an async request writes.
      wait_for('dismissal saved', polling_interval: 0.1) do
        Users::BroadcastMessageDismissal.exists?(user: user, broadcast_message: broadcast_message)
      end

      gitlab_sign_out(user)

      sign_in_user.call(user)

      visit path

      expect_message_dismissed
    end
  end

  describe 'banner type' do
    let_it_be(:broadcast_message) { create(:broadcast_message, message: 'SampleMessage') }

    it_behaves_like 'a Broadcast Messages'

    it 'is not dismissible' do
      sign_in(user)

      visit path

      expect(page).to have_no_css(".js-dismiss-current-broadcast-notification[data-id=#{broadcast_message.id}]")
    end

    it 'does not replace placeholders' do
      create(:broadcast_message, message: 'Hi {{name}}')

      sign_in(user)

      visit path

      expect(page).to have_text 'Hi {{name}}'
    end
  end

  describe 'dismissible banner type' do
    let_it_be(:broadcast_message) { create(:broadcast_message, dismissable: true, message: 'SampleMessage') }

    it_behaves_like 'a Broadcast Messages'

    it_behaves_like 'a dismissible Broadcast Messages'
  end

  describe 'notification type' do
    let_it_be(:broadcast_message) { create(:broadcast_message, :notification, message: 'SampleMessage') }

    it_behaves_like 'a Broadcast Messages', :notification

    it_behaves_like 'a dismissible Broadcast Messages'

    it 'replaces placeholders' do
      create(:broadcast_message, :notification, message: 'Hi {{name}}')

      sign_in(user)

      visit path

      expect(page).to have_text "Hi #{user.name}"
    end
  end

  context 'with omniauth' do
    it_behaves_like 'a dismissible Broadcast Messages' do
      let_it_be(:broadcast_message) { create(:broadcast_message, :notification, message: 'SampleMessage') }
      let_it_be(:user) { create(:omniauth_user, extern_uid: 'example-uid', provider: 'saml') }
      let(:sign_in_user) { ->(user) { gitlab_sign_in_via('saml', user, 'example-uid') } }

      before do
        stub_omniauth_saml_config(enabled: true, auto_link_saml_user: true)
      end
    end
  end

  def expect_to_be_on_explore_projects_page
    within_testid('explore-projects-title') do
      expect(page).to have_text 'Explore projects'
    end
  end

  def expect_message_dismissed
    expect(page).to have_no_text 'SampleMessage'
  end
end
