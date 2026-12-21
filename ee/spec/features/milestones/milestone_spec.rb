# frozen_string_literal: true

require 'spec_helper'

RSpec.describe "User views milestone detail", feature_category: :team_planning do
  let_it_be(:group) { create(:group, :public) }
  let_it_be_with_reload(:project) { create(:project, :repository, group: group) }
  let_it_be_with_reload(:no_access_project) { create(:project, :repository, group: group) }
  let_it_be(:milestone) { create(:milestone, group: group) }
  let_it_be(:user) { create(:project_member, :developer, user: create(:user), project: project).user }

  def sidebar_release_block
    find_by_testid('milestone-sidebar-releases')
  end

  before do
    stub_licensed_features(group_milestone_project_releases: true)
    sign_in(user)
  end

  context 'when the milestone is not associated with a release' do
    before do
      visit group_milestone_path(group, milestone)
    end

    it 'shows "None" in the "Releases" section' do
      expect(sidebar_release_block).to have_text 'Releases None'
    end
  end

  context 'when the milestone is associated with one release' do
    before do
      create(:release, project: project, name: 'Version 5', milestones: [milestone])

      visit group_milestone_path(group, milestone)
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

      visit group_milestone_path(group, milestone)
    end

    it 'shows a shortened list of releases in the "Releases" section' do
      expect(sidebar_release_block).to have_text 'Releases Version 10 • Version 9 • Version 8 • 3 more releases'
    end
  end

  context 'when the milestone is associated with unavailable releases' do
    it 'only shows releases that user has access to' do
      create(:release, name: 'PUBLIC RELEASE', project: project, milestones: [milestone])
      create(:release, name: 'PRIVATE RELEASE', project: no_access_project, milestones: [milestone])

      visit group_milestone_path(group, milestone)

      expect(sidebar_release_block).to have_text 'PUBLIC RELEASE'
      expect(sidebar_release_block).to have_no_text 'PRIVATE RELEASE'
      expect(sidebar_release_block).to have_text '1 more release'
    end
  end
end
