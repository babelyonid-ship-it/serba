# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'unsupported work item types use legacy issue views', :js, feature_category: :team_planning do
  let_it_be(:project) { create(:project, :private) }
  let_it_be(:incident)  { create(:work_item, :incident, project: project) }

  let_it_be(:user) { create(:user) }

  before_all do
    project.add_developer(user)
  end

  shared_examples 'a work item that renders using the legacy issue view' do
    before do
      sign_in(user)
    end

    it 'verifies presence of legacy issue elements and absence of work item elements' do
      visit project_issue_path(project, work_item)

      # Work item app didn't render
      expect(page).to have_no_css('.work-item-view')
      # Legacy issue app rendered
      expect(page).to have_css('.issuable-details')
    end
  end

  context 'when work item is incident' do
    let(:work_item) { incident }

    it_behaves_like 'a work item that renders using the legacy issue view'
  end
end
