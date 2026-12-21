# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Projects::FeatureFlagsUserListsController, feature_category: :feature_flags do
  let_it_be(:project) { create(:project) }
  let_it_be(:reporter) { create(:user, reporter_of: project) }
  let_it_be(:developer) { create(:user, developer_of: project) }

  describe 'GET /:namespace/:project/-/feature_flags_user_lists' do
    it 'redirects when the user is unauthenticated' do
      get project_feature_flags_user_lists_path(project)

      expect(response).to redirect_to(new_user_session_path)
    end

    it 'returns not found if the user does not belong to the project' do
      user = create(:user)
      sign_in(user)

      get project_feature_flags_user_lists_path(project)

      expect(response).to have_gitlab_http_status(:not_found)
    end

    it 'returns not found for a reporter' do
      sign_in(reporter)

      get project_feature_flags_user_lists_path(project)

      expect(response).to have_gitlab_http_status(:not_found)
    end

    it 'renders the index page for a developer' do
      sign_in(developer)

      get project_feature_flags_user_lists_path(project)

      expect(response).to have_gitlab_http_status(:ok)
    end
  end

  describe 'GET /:namespace/:project/-/feature_flags_user_lists/new' do
    it 'redirects when the user is unauthenticated' do
      get new_project_feature_flags_user_list_path(project)

      expect(response).to redirect_to(new_user_session_path)
    end

    it 'returns not found if the user does not belong to the project' do
      user = create(:user)
      sign_in(user)

      get new_project_feature_flags_user_list_path(project)

      expect(response).to have_gitlab_http_status(:not_found)
    end

    it 'returns not found for a reporter' do
      sign_in(reporter)

      get new_project_feature_flags_user_list_path(project)

      expect(response).to have_gitlab_http_status(:not_found)
    end

    it 'renders the new page for a developer' do
      sign_in(developer)

      get new_project_feature_flags_user_list_path(project)

      expect(response).to have_gitlab_http_status(:ok)
    end
  end

  describe 'GET /:namespace/:project/-/feature_flags_user_lists/:iid/edit' do
    before do
      sign_in(developer)
    end

    it 'renders the edit page for a developer' do
      list = create(:operations_feature_flag_user_list, project: project)

      get edit_project_feature_flags_user_list_path(project, list.iid)

      expect(response).to have_gitlab_http_status(:ok)
    end

    it 'returns not found for a reporter' do
      list = create(:operations_feature_flag_user_list, project: project)
      sign_in(reporter)

      get edit_project_feature_flags_user_list_path(project, list.iid)

      expect(response).to have_gitlab_http_status(:not_found)
    end

    it 'returns not found with an iid that does not exist' do
      list = create(:operations_feature_flag_user_list, project: project)

      get edit_project_feature_flags_user_list_path(project, list.iid + 1)

      expect(response).to have_gitlab_http_status(:not_found)
    end

    it 'returns not found for a list belonging to another project' do
      other_project = create(:project)
      list = create(:operations_feature_flag_user_list, project: other_project)

      get edit_project_feature_flags_user_list_path(project, list.iid)

      expect(response).to have_gitlab_http_status(:not_found)
    end
  end

  describe 'GET /:namespace/:project/-/feature_flags_user_lists/:iid' do
    before do
      sign_in(developer)
    end

    it 'renders the page for a developer' do
      list = create(:operations_feature_flag_user_list, project: project)

      get project_feature_flags_user_list_path(project, list.iid)

      expect(response).to have_gitlab_http_status(:ok)
    end

    it 'returns not found for a reporter' do
      list = create(:operations_feature_flag_user_list, project: project)
      sign_in(reporter)

      get project_feature_flags_user_list_path(project, list.iid)

      expect(response).to have_gitlab_http_status(:not_found)
    end

    it 'returns not found with an iid that does not exist' do
      list = create(:operations_feature_flag_user_list, project: project)

      get project_feature_flags_user_list_path(project, list.iid + 1)

      expect(response).to have_gitlab_http_status(:not_found)
    end

    it 'returns not found for a list belonging to another project' do
      other_project = create(:project)
      list = create(:operations_feature_flag_user_list, project: other_project)

      get project_feature_flags_user_list_path(project, list.iid)

      expect(response).to have_gitlab_http_status(:not_found)
    end
  end

  describe 'per-action permissions' do
    using RSpec::Parameterized::TableSyntax

    let_it_be(:list) { create(:operations_feature_flag_user_list, project: project) }

    let(:all_permissions) do
      %i[read_feature_flag_user_list create_feature_flag_user_list update_feature_flag_user_list
        delete_feature_flag_user_list]
    end

    before do
      sign_in(developer)
    end

    where(:path_helper, :with_iid, :permission) do
      :project_feature_flags_user_lists_path     | false | :read_feature_flag_user_list
      :project_feature_flags_user_list_path      | true  | :read_feature_flag_user_list
      :new_project_feature_flags_user_list_path  | false | :create_feature_flag_user_list
      :edit_project_feature_flags_user_list_path | true  | :update_feature_flag_user_list
    end

    with_them do
      let(:path) { with_iid ? public_send(path_helper, project, list.iid) : public_send(path_helper, project) }

      it 'returns not found without its permission' do
        stub_ability(developer, project, permission => false)

        get path

        expect(response).to have_gitlab_http_status(:not_found)
      end

      it 'succeeds with only its permission' do
        stub_ability(developer, project, **(all_permissions - [permission]).index_with(false))

        get path

        expect(response).to have_gitlab_http_status(:ok)
      end
    end
  end
end
