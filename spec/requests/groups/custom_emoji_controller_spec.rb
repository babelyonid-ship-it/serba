# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Groups::CustomEmojiController, feature_category: :code_review_workflow do
  let_it_be(:group) { create(:group, :public) }

  describe 'GET #index' do
    before do
      get group_custom_emoji_index_url(group)
    end

    it { expect(response).to have_gitlab_http_status(:ok) }
  end

  describe 'GET #new' do
    subject(:get_new_page) { get new_group_custom_emoji_url(group) }

    context 'when the user can create custom emoji' do
      let_it_be(:developer) { create(:user, developer_of: group) }

      before do
        sign_in(developer)
      end

      it 'renders the page' do
        get_new_page

        expect(response).to have_gitlab_http_status(:ok)
      end
    end

    context 'when the user cannot create custom emoji' do
      let_it_be(:reporter) { create(:user, reporter_of: group) }

      before do
        sign_in(reporter)
      end

      it 'returns not found' do
        get_new_page

        expect(response).to have_gitlab_http_status(:not_found)
      end
    end

    context 'when the user is not signed in' do
      it 'redirects to the sign-in page' do
        get_new_page

        expect(response).to redirect_to(new_user_session_path)
      end
    end
  end
end
