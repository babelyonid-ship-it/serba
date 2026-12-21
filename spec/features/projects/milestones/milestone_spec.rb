# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Project milestone', :js, feature_category: :team_planning do
  let(:user) { create(:user) }
  let(:project) { create(:project, name: 'test', namespace: user.namespace) }
  let(:milestone) { create(:milestone, project: project) }
  let(:active_tab_selector) { '[role="tab"][aria-selected="true"]' }

  def visit_milestone
    visit project_milestone_path(project, milestone)
  end

  def sidebar_release_block
    find_by_testid('milestone-sidebar-releases')
  end

  before do
    sign_in(user)
  end

  context 'when project has enabled issues' do
    before do
      visit_milestone
    end

    it 'shows work items tab' do
      within('#content-body') do
        expect(page).to have_link 'Work items', href: '#tab-issues'
        expect(page).to have_selector active_tab_selector, count: 1
        expect(find(active_tab_selector)).to have_text 'Work items'
      end
    end

    it 'shows Work item stats' do
      expect(find('.milestone-sidebar')).to have_text 'Work items 0'
    end

    it 'shows link to browse and add issues' do
      within('.milestone-sidebar') do
        expect(page).to have_link 'New issue'
        expect(page).to have_link 'Open: 0'
        expect(page).to have_link 'Closed: 0'
      end
    end
  end

  context 'when clicking on other tabs' do
    using RSpec::Parameterized::TableSyntax

    where(:tab_text, :href) do
      'Merge requests' | '#tab-merge-requests'
      'Participants'   | '#tab-participants'
      'Labels'         | '#tab-labels'
    end

    with_them do
      before do
        visit_milestone
        click_link(tab_text, href: href)
      end

      it 'shows the merge requests tab and panel' do
        within('#content-body') do
          expect(find(active_tab_selector)).to have_text tab_text
          expect(find(href)).to be_visible
        end
      end

      it 'sets the location hash' do
        expect(current_url).to end_with(href)
      end
    end

    context 'with the merge requests tab' do
      before do
        visit_milestone
        click_link('Merge requests', href: '#tab-merge-requests')
      end

      it 'shows the merge requests panel content' do
        within('#content-body') do
          expect(page).to have_text('Work in progress')
        end
      end
    end
  end

  context 'when project has disabled issues' do
    before do
      create(:issue, project: project, milestone: milestone)
      project.project_feature.update_attribute(:issues_access_level, ProjectFeature::DISABLED)

      visit_milestone
    end

    it 'does not show any work items under the work items tab' do
      within('#content-body') do
        expect(find(active_tab_selector)).to have_text 'Work items'
        expect(page).to have_no_css '.issuable-row'
      end
    end

    it 'hides work items stats' do
      expect(find('.milestone-sidebar')).to have_no_text 'Work items 0'
    end

    it 'hides new issue button' do
      within('.milestone-sidebar') do
        expect(page).to have_no_link 'New issue'
      end
    end

    it 'does not show an informative message' do
      expect(page).to have_no_text('No work items in this milestone')
    end
  end

  context 'when project has an issue' do
    before do
      create(:issue, project: project, milestone: milestone)
      visit_milestone
    end

    it 'shows the total MR and issue counts in the sidebar' do
      aggregate_failures 'MR and issue items' do
        expect(find('.milestone-sidebar .issues')).to have_text 'Work items 1'
        expect(find('.milestone-sidebar .merge-requests')).to have_text 'Merge requests 0'
      end
    end

    it 'hides and shows the sidebar with the panel header toggle' do
      click_button 'Hide sidebar'

      expect(page).to have_no_css('.milestone-sidebar')

      click_button 'Show sidebar'

      expect(page).to have_css('.milestone-sidebar')
    end
  end

  context 'when the milestone is not associated with a release' do
    before do
      visit_milestone
    end

    it 'shows "None" in the "Releases" section' do
      expect(sidebar_release_block).to have_text 'Releases None'
    end
  end

  context 'when the milestone is associated with one release' do
    before do
      create(:release, project: project, name: 'Version 5', milestones: [milestone])
      visit_milestone
    end

    it 'shows "Version 5" in the "Release" section' do
      expect(sidebar_release_block).to have_text 'Release Version 5'
    end
  end

  context 'when the milestone is associated with multiple releases' do
    before do
      (5..10).each do |num|
        released_at = Time.zone.parse('2019-10-04') + num.months
        create(:release, project: project, name: "Version #{num}", milestones: [milestone], released_at: released_at)
      end

      visit_milestone
    end

    it 'shows a shortened list of releases in the "Releases" section' do
      expect(sidebar_release_block).to have_text 'Releases Version 10 • Version 9 • Version 8 • 3 more releases'
    end
  end
end
