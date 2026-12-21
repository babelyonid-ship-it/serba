# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Projects::SavedViews', feature_category: :planning_views do
  let_it_be(:project) { create(:project) }
  let_it_be(:user, freeze: false) { create(:user, developer_of: project) }

  before do
    sign_in(user)
  end

  describe 'GET /projects/:project/-/views/:id' do
    context 'when feature is enabled' do
      subject(:show_saved_view) { get project_saved_view_path(project, non_existing_record_id) }

      it 'renders the work items index' do
        show_saved_view

        expect(response).to have_gitlab_http_status(:ok)
        expect(response.body).to include('id="js-work-items"')
      end
    end

    context 'when user is not authenticated' do
      subject(:show_saved_view) { get project_saved_view_path(project, non_existing_record_id) }

      before do
        sign_out(user)
      end

      it 'redirects to sign in' do
        show_saved_view

        expect(response).to redirect_to(new_user_session_path)
      end
    end
  end
end
