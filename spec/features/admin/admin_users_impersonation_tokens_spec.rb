# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Admin > Users > Impersonation Tokens', :js, feature_category: :system_access do
  include Spec::Support::Helpers::ModalHelpers
  include Features::AccessTokenHelpers

  let(:organization) { create(:organization) }
  let(:admin) { create(:admin, organizations: [organization]) }
  let!(:user) { create(:user, organizations: [organization]) }

  before do
    sign_in(admin)
    enable_admin_mode!(admin)
  end

  describe 'token creation' do
    it 'allows creation of a token', :aggregate_failures do
      name = 'Hello World'
      expires_at = 1.month.from_now.to_date

      visit admin_user_impersonation_tokens_path(user_id: user.username)
      click_button s_('AccessTokens|Generate token')
      fill_in 'Token name', with: name
      fill_in 'Expiration date', with: expires_at.iso8601
      find_field('Expiration date').native.send_keys :enter

      # Scopes
      check 'read_api'
      check 'read_user'

      click_on s_('AccessTokens|Generate token')

      expect(access_token_table).to have_text(name)
      expect(access_token_table).to have_text('in')
      expect(access_token_table).to have_text('read_api')
      expect(access_token_table).to have_text('read_user')
      tokens = PersonalAccessTokensFinder.new(impersonation: true, user: user).execute
      expect(tokens.count).to equal(1)
      expect(tokens.first.expires_at).to eq(expires_at)
      expect(new_access_token).to match(/[\w-]{20}/)
    end
  end

  context 'with existing tokens' do
    let!(:impersonation_token) do
      create(:personal_access_token, :impersonation, user: user, organization: organization)
    end

    let!(:personal_access_token) { create(:personal_access_token, user: user, organization: organization) }

    it 'only shows impersonation tokens', :aggregate_failures do
      visit admin_user_impersonation_tokens_path(user_id: user.username)

      expect(access_token_table).to have_text(impersonation_token.name)
      expect(access_token_table).to have_no_text(personal_access_token.name)
    end

    it 'shows absolute times' do
      admin.update!(time_display_relative: false)
      visit admin_user_impersonation_tokens_path(user_id: user.username)

      expect(access_token_table).to have_text(impersonation_token.expires_at.strftime('%b %-d'))
    end

    context 'when token has not been used' do
      it 'shows "Never" as the value' do
        visit admin_user_impersonation_tokens_path(user_id: user.username)

        expect(last_used_ip).to have_text('Last used: Never')
      end
    end

    context 'when token has been used from an IP' do
      let(:current_ip_address) { '127.0.0.1' }

      before do
        impersonation_token.last_used_ips << Authn::PersonalAccessTokenLastUsedIp.new(
          organization: impersonation_token.organization,
          ip_address: current_ip_address)
      end

      it 'shows the current_ip_address in last_used_ips' do
        visit admin_user_impersonation_tokens_path(user_id: user.username)

        expect(last_used_ips).to have_text("IP: #{current_ip_address}")
      end
    end

    it 'allows revocation of an active token' do
      visit admin_user_impersonation_tokens_path(user_id: user.username)
      access_token_options.click
      accept_gl_confirm(button_text: s_('AccessTokens|Revoke')) { click_on s_('AccessTokens|Revoke') }

      expect(access_token_table).to have_text(s_('AccessTokens|No access tokens'))
    end

    it 'rotates a token and displays the new one', :aggregate_failures do
      visit admin_user_impersonation_tokens_path(user_id: user.username)
      access_token_options.click
      accept_gl_confirm(button_text: s_('AccessTokens|Rotate')) { click_on s_('AccessTokens|Rotate') }

      expect(access_token_table).to have_text(impersonation_token.name)
      expect(new_access_token).to match(/[\w-]{20}/)

      lifetime = impersonation_token.expires_at - impersonation_token.created_at.to_date
      expect(PersonalAccessToken.find_by(previous_personal_access_token_id: impersonation_token.id))
        .to have_attributes(impersonation: true, user: user, expires_at: Date.current + lifetime)
    end

    it 'displays an error when rotating a revoked token' do
      visit admin_user_impersonation_tokens_path(user_id: user.username)
      access_token_options.click

      accept_gl_confirm(button_text: s_('AccessTokens|Rotate')) do
        impersonation_token.revoke!
        click_on s_('AccessTokens|Rotate')
      end

      expect(page).to have_content(s_('AccessTokens|Token already revoked'))
    end
  end

  describe "impersonation disabled state" do
    before do
      stub_config_setting(impersonation_enabled: false)
    end

    it "does not show impersonation tokens tab" do
      visit admin_user_path(user)

      expect(page).to have_no_content("Impersonation Tokens")
    end
  end

  context 'when migrate_impersonation_tokens is disabled' do
    before do
      stub_feature_flags(migrate_impersonation_tokens: false)
    end

    describe "token creation" do
      it "allows creation of a token" do
        name = 'Hello World'

        visit admin_user_impersonation_tokens_path(user_id: user.username)
        click_button 'Add new token'
        fill_in "Token name", with: name

        # Set date to 1st of next month
        find_field("Expiration date").click
        find(".pika-next").click
        click_on "1"

        # Scopes
        check "read_api"
        check "read_user"

        click_on "Create impersonation token"

        expect(active_access_tokens).to have_text(name)
        expect(active_access_tokens).to have_text('in')
        expect(active_access_tokens).to have_text('read_api')
        expect(active_access_tokens).to have_text('read_user')
        expect(PersonalAccessTokensFinder.new(impersonation: true, organization: organization).execute.count)
          .to equal(1)
        expect(created_access_token).to match(/[\w-]{20}/)
      end
    end

    describe 'active tokens' do
      let!(:impersonation_token) do
        create(:personal_access_token, :impersonation, user: user, organization: organization)
      end

      let!(:personal_access_token) { create(:personal_access_token, user: user, organization: organization) }

      it 'only shows impersonation tokens' do
        visit admin_user_impersonation_tokens_path(user_id: user.username)

        expect(active_access_tokens).to have_text(impersonation_token.name)
        expect(active_access_tokens).to have_no_text(personal_access_token.name)
        expect(active_access_tokens).to have_text('in')
      end

      it 'shows absolute times' do
        admin.update!(time_display_relative: false)
        visit admin_user_impersonation_tokens_path(user_id: user.username)

        expect(active_access_tokens).to have_text(personal_access_token.expires_at.strftime('%b %-d'))
      end

      context 'when token has no Last Used IPs' do
        it 'shows "-" as the value' do
          visit admin_user_impersonation_tokens_path(user_id: user.username)

          expect(active_access_tokens).to have_css('td[data-label="Last Used IPs"]', text: '-')
        end
      end

      context 'when token has Last Used IPs' do
        let(:current_ip_address) { '127.0.0.1' }

        before do
          impersonation_token.last_used_ips << Authn::PersonalAccessTokenLastUsedIp.new(
            organization: impersonation_token.organization,
            ip_address: current_ip_address)
        end

        it 'shows the current_ip_address in last_used_ips' do
          visit admin_user_impersonation_tokens_path(user_id: user.username)

          expect(active_access_tokens).to have_css('td[data-label="Last Used IPs"]', text: current_ip_address)
        end
      end
    end

    describe "inactive tokens" do
      let!(:impersonation_token) do
        create(:personal_access_token, :impersonation, user: user, organization: organization)
      end

      it "allows revocation of an active impersonation token" do
        visit admin_user_impersonation_tokens_path(user_id: user.username)

        accept_gl_confirm(button_text: 'Revoke') { click_on "Revoke" }

        expect(active_access_tokens).to have_text("This user has no active impersonation tokens.")
      end

      it "removes expired tokens from 'active' section" do
        impersonation_token.update!(expires_at: 5.days.ago)

        visit admin_user_impersonation_tokens_path(user_id: user.username)

        expect(active_access_tokens).to have_text("This user has no active impersonation tokens.")
      end
    end

    describe "rotating tokens" do
      let!(:impersonation_token) do
        create(:personal_access_token, :impersonation, user: user, organization: organization)
      end

      it "displays the newly created token" do
        visit admin_user_impersonation_tokens_path(user_id: user.username)

        accept_gl_confirm(button_text: s_('AccessTokens|Rotate')) { click_on s_('AccessTokens|Rotate') }

        expect(page).to have_content("Your new impersonation token has been created.")
        expect(active_access_tokens).to have_text(impersonation_token.name)
        expect(created_access_token).to match(/[\w-]{20}/)
      end

      context "when rotation fails" do
        it "displays an error message" do
          visit admin_user_impersonation_tokens_path(user_id: user.username)

          accept_gl_confirm(button_text: s_('AccessTokens|Rotate')) do
            impersonation_token.revoke!
            click_on s_('AccessTokens|Rotate')
          end

          expect(page).to have_content(s_('AccessTokens|Token already revoked'))
        end
      end
    end
  end
end
