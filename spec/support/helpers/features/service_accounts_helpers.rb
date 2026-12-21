# frozen_string_literal: true

module Features
  module ServiceAccountsHelpers
    def open_service_account_options
      find('[data-testid="cell-options"] button').click
    end

    def navigate_to_token_management(path)
      visit path

      open_service_account_options
      click_button s_('ServiceAccounts|Manage access tokens')

      within_testid('access-token-table') do
        expect(page).to have_no_css('.gl-spinner')
      end
    end
  end
end
