# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Branches (JavaScript fixtures)', feature_category: :source_code_management do
  include JavaScriptFixturesHelpers

  let_it_be(:namespace, freeze: false) { create(:namespace, name: 'frontend-fixtures') }
  let_it_be(:project, freeze: false) { create(:project, :repository, namespace: namespace, path: 'branches-project') }
  let_it_be(:user, freeze: false) { project.first_owner }

  after(:all) do
    remove_repository(project)
  end

  describe Projects::BranchesController, '(JavaScript fixtures)', type: :controller do
    render_views

    before do
      sign_in(user)
    end

    it 'branches/new_branch.html' do
      get :new, params: {
        namespace_id: project.namespace.to_param,
        project_id: project
      }

      expect(response).to be_successful
    end
  end

  describe API::Branches, '(JavaScript fixtures)', type: :request do
    include ApiHelpers

    it 'api/branches/branches.json' do
      # Search "ma" matches branches with mixed default/protected states:
      # master (default, protected), markdown (protected) and
      # many_files (not protected).
      get api("/projects/#{project.id}/repository/branches?search=ma", user)

      expect(response).to be_successful
    end
  end
end
