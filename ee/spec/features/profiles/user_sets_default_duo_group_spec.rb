# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'User sets a default GitLab Duo group', feature_category: :web_chat do
  include ListboxHelpers

  let_it_be_with_reload(:user) { create(:user, :with_namespace) }
  let_it_be(:mobile_group) { create(:group, name: 'Mobile', developers: user) }
  let_it_be(:platform_group) { create(:group, name: 'Platform', developers: user) }

  before do
    stub_application_setting(
      duo_features_enabled: duo_features_enabled,
      lock_duo_features_enabled: lock_duo_features_enabled
    )

    sign_in(user)
    visit profile_preferences_path
  end

  context 'when GitLab Duo is off by default', :js do
    let(:duo_features_enabled) { false }
    let(:lock_duo_features_enabled) { false }

    it 'lists the top-level groups and saves the selected one', :aggregate_failures do
      click_link 'AI assistance'

      within_fieldset('Default group') do
        toggle_listbox
        expect_listbox_items([mobile_group.name, platform_group.name])
        select_listbox_item(platform_group.name)
      end

      click_button 'Save changes'

      expect(page).to have_text('Preferences saved.')
      expect(user.reload.user_preference.duo_default_namespace_id).to eq(platform_group.id)
    end
  end

  context 'when GitLab Duo is always off' do
    let(:duo_features_enabled) { false }
    let(:lock_duo_features_enabled) { true }

    it 'does not offer a default group', :aggregate_failures do
      expect(page).to have_title(/Preferences/)
      expect(page).to have_no_css('[data-name="user[duo_default_namespace_id]"]')
    end
  end
end
