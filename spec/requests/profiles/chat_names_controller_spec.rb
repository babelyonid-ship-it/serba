# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Profiles::ChatNamesController, feature_category: :integrations do
  let_it_be(:user) { create(:user, :with_namespace) }

  before do
    sign_in(user)
  end

  describe 'GET /-/user_settings/integration_accounts/new' do
    context 'when the token has expired' do
      let(:token) { 'expired_token' }

      before do
        allow_next_instance_of(Gitlab::ChatNameToken) do |instance|
          allow(instance).to receive(:get).and_return(nil)
        end
      end

      it 'renders the expired view with a 410 Gone status', :aggregate_failures do
        get new_user_settings_integration_account_path(token: token)

        expect(response).to have_gitlab_http_status(:gone)
        expect(response.body).to include(s_('Integrations|This link has expired'))
      end
    end

    context 'when the token is valid' do
      let(:token) { 'valid_token' }
      let(:chat_name_params) do
        {
          team_id: 'T123',
          chat_id: 'U123',
          chat_name: 'test_user'
        }
      end

      before do
        allow_next_instance_of(Gitlab::ChatNameToken) do |instance|
          allow(instance).to receive(:get).and_return(chat_name_params)
        end
      end

      it 'does not treat the token as expired' do
        get new_user_settings_integration_account_path(token: token)

        expect(response).to have_gitlab_http_status(:ok)
      end
    end
  end

  describe 'POST /-/user_settings/integration_accounts' do
    let(:token) { 'valid_token' }
    let(:chat_name_token_double) { instance_double(Gitlab::ChatNameToken) }
    let(:chat_name_params) do
      {
        team_id: 'T123',
        chat_id: 'U123',
        chat_name: 'test_user'
      }
    end

    before do
      allow(Gitlab::ChatNameToken).to receive(:new).with(token).and_return(chat_name_token_double)
      allow(chat_name_token_double).to receive(:get).and_return(chat_name_params)
      allow(chat_name_token_double).to receive(:delete)
    end

    context 'when save succeeds' do
      it 'sets success flash message and redirects', :aggregate_failures do
        post user_settings_integration_accounts_path, params: { token: token }

        expect(flash[:notice]).to eq(format(_('Authorized %{new_chat_name}'), new_chat_name: 'test_user'))
        expect(response).to redirect_to(user_settings_integration_accounts_path)
      end
    end

    context 'when save fails' do
      it 'sets error flash message and redirects', :aggregate_failures do
        allow_next_instance_of(ChatName) do |instance|
          allow(instance).to receive(:save).and_return(false)
        end

        post user_settings_integration_accounts_path, params: { token: token }

        expect(flash[:alert]).to eq(s_('Integrations|Could not authorize integration account nickname. Try again!'))
        expect(response).to redirect_to(user_settings_integration_accounts_path)
      end
    end
  end

  describe 'DELETE /-/user_settings/integration_accounts/:id' do
    let_it_be(:chat_name) { create(:chat_name, user: user) }

    it 'destroys the chat_name' do
      expect { delete user_settings_integration_account_path(chat_name) }
        .to change { ChatName.count }.by(-1)
    end

    it 'redirects to the integration accounts page' do
      delete user_settings_integration_account_path(chat_name)

      expect(response).to redirect_to(user_settings_integration_accounts_path)
    end

    context 'when destroy fails' do
      it 'sets error flash message and redirects', :aggregate_failures do
        # #destroy would rarely fail naturally, so we force it to return false
        allow_next_found_instance_of(ChatName) do |instance|
          allow(instance).to receive(:destroy).and_return(false)
        end

        delete user_settings_integration_account_path(chat_name)

        expect(flash[:alert]).to eq(
          format(_('Could not delete account nickname %{chat_name}.'), chat_name: chat_name.chat_name)
        )
        expect(response).to redirect_to(user_settings_integration_accounts_path)
      end
    end
  end
end
