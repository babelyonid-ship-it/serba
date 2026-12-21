# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Thread Comments Merge Request', :js, feature_category: :source_code_management do
  let_it_be(:user) { create(:user) }
  let_it_be(:project) { create(:project, :repository) }

  let(:merge_request) { create(:merge_request, source_project: project) }

  before_all do
    project.add_maintainer(user)
  end

  before do
    sign_in(user)

    visit project_merge_request_path(project, merge_request)
  end

  it_behaves_like 'thread comments for merge request'
end
