# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Admin identity form', :js, feature_category: :system_access do
  let_it_be(:admin) { create(:admin) }
  let_it_be(:user) { create(:user) }

  before do
    allow(Gitlab::Auth::OAuth::Provider).to receive(:providers).and_return([:github, :group_saml])

    sign_in(admin)
    enable_admin_mode!(admin)
  end

  context 'when editing a non-Group-SAML identity' do
    let_it_be(:identity) { create(:identity, user: user, extern_uid: 'uid-123') }

    it 'shows the Provider ID field only when Group SAML is selected' do
      visit edit_admin_user_identity_path(user, identity)

      expect(page).to have_select('identity[provider]')
      expect(page).to have_no_field('Provider ID')

      select 'Group Saml (group_saml)', from: 'identity[provider]'

      expect(page).to have_field('Provider ID')
    end
  end

  context 'when the identity is already Group SAML' do
    let_it_be(:identity) { create(:group_saml_identity, user: user, extern_uid: 'uid-123') }

    it 'shows the Provider ID field on load and hides it after another provider is selected' do
      visit edit_admin_user_identity_path(user, identity)

      expect(page).to have_field('Provider ID')

      select 'GitHub (github)', from: 'identity[provider]'

      expect(page).to have_no_field('Provider ID')
    end
  end
end
