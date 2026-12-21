# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'User views issue designs', :js, feature_category: :design_management do
  include DesignManagementTestHelpers

  let_it_be(:project) { create(:project_empty_repo, :public) }
  let_it_be(:issue) { create(:issue, project: project) }
  let_it_be(:design) { create(:design, :with_file, issue: issue) }

  before do
    enable_design_management
  end

  context 'when navigating from the issue view' do
    before do
      visit project_issue_path(project, issue)
    end

    it 'fetches list of designs' do
      expect(page).to have_css('.js-design-list-item', count: 1)
    end
  end

  context 'when navigating directly to the individual design view' do
    before do
      visit designs_project_issue_path(project, issue, vueroute: design.filename)
    end

    it 'sees the design' do
      expect(page).to have_css('.js-design-detail')
    end
  end
end
