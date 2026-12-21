# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Profiles::PreferencesController, feature_category: :user_profile do
  let(:user) { create(:user) }

  before do
    sign_in(user)
  end

  describe 'GET /-/profile/preferences' do
    it 'renders the preferences form for the current user', :aggregate_failures do
      get profile_preferences_path

      expect(response).to have_gitlab_http_status(:ok)
      expect(response.body).to have_css("form#profile-preferences-form[action='#{profile_preferences_path}']")
      expect(response.body).to have_css('#js-profile-preferences-app')
    end
  end

  describe 'PATCH /-/profile/preferences' do
    def go(params: {}, format: :json)
      params.reverse_merge!(
        color_mode_id: '1',
        color_scheme_id: '1',
        dashboard: 'stars',
        theme_id: '1'
      )

      patch profile_preferences_path(format: format), params: { user: params }
    end

    context 'on successful update' do
      it 'responds with success', :aggregate_failures do
        go

        expect(response).to have_gitlab_http_status(:ok)
        expect(response.parsed_body['message']).to eq _('Preferences saved.')
        expect(response.parsed_body['type']).to eq('notice')
      end

      it "changes the user's preferences" do
        prefs = {
          color_mode_id: '2',
          color_scheme_id: '2',
          diffs_deletion_color: '#123456',
          diffs_addition_color: '#abcdef',
          dashboard: 'stars',
          theme_id: '2',
          first_day_of_week: '1',
          preferred_language: 'ja',
          tab_width: '5',
          project_shortcut_buttons: 'false',
          keyboard_shortcuts_enabled: 'false',
          emoji_autocomplete_enabled: 'false',
          emoji_skin_tone: 'medium',
          markdown_shift_enter_line_break: 'true',
          render_whitespace_in_code: 'true',
          extensions_marketplace_enabled: '1'
        }

        go params: prefs

        expect(user.reload).to have_attributes(
          color_mode_id: 2,
          color_scheme_id: 2,
          diffs_deletion_color: '#123456',
          diffs_addition_color: '#abcdef',
          dashboard: 'stars',
          theme_id: 2,
          first_day_of_week: 1,
          preferred_language: 'ja',
          tab_width: 5,
          project_shortcut_buttons: false,
          keyboard_shortcuts_enabled: false,
          emoji_autocomplete_enabled: false,
          emoji_skin_tone: 'medium',
          markdown_shift_enter_line_break: true,
          render_whitespace_in_code: true,
          extensions_marketplace_opt_in_status: 'enabled',
          # Default marketplace_home_url based on Open VSX
          extensions_marketplace_opt_in_url: 'https://open-vsx.org'
        )
      end
    end

    context 'on failed update' do
      it 'responds with error', :aggregate_failures do
        allow_next_instance_of(Users::UpdateService) do |service|
          allow(service).to receive(:execute).and_return({ status: :error })
        end

        go

        expect(response).to have_gitlab_http_status(:bad_request)
        expect(response.parsed_body['message']).to eq _('Failed to save preferences.')
        expect(response.parsed_body['type']).to eq('alert')
      end
    end

    context 'on invalid dashboard setting' do
      it 'responds with error', :aggregate_failures do
        prefs = { dashboard: 'invalid' }

        go params: prefs

        expect(response).to have_gitlab_http_status(:bad_request)
        expect(response.parsed_body['message']).to match(/\AFailed to save preferences \(.+\)\.\z/)
        expect(response.parsed_body['type']).to eq('alert')
      end
    end

    context 'on invalid diffs colors setting' do
      it 'responds with error for diffs_deletion_color', :aggregate_failures do
        prefs = { diffs_deletion_color: '#1234567' }

        go params: prefs

        expect(response).to have_gitlab_http_status(:bad_request)
        expect(response.parsed_body['message']).to eq _('Failed to save preferences.')
        expect(response.parsed_body['type']).to eq('alert')
      end

      it 'responds with error for diffs_addition_color', :aggregate_failures do
        prefs = { diffs_addition_color: '#1234567' }

        go params: prefs

        expect(response).to have_gitlab_http_status(:bad_request)
        expect(response.parsed_body['message']).to eq _('Failed to save preferences.')
        expect(response.parsed_body['type']).to eq('alert')
      end
    end

    context 'on enabled_following setting' do
      it 'updates enabled_following preference of user' do
        prefs = { enabled_following: false }

        go params: prefs
        user.reload

        expect(user.enabled_following).to be(false)
      end
    end
  end
end
