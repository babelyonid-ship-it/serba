# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Group milestones', feature_category: :team_planning do
  let_it_be(:group) { create(:group) }
  let_it_be_with_reload(:project) { create(:project_empty_repo, group: group) }
  let_it_be_with_reload(:user) { create(:group_member, :maintainer, user: create(:user), group: group).user }

  around do |example|
    freeze_time { example.run }
  end

  before do
    sign_in(user)
  end

  context 'when creating a milestone', :js do
    before do
      visit new_group_milestone_path(group)
    end

    it 'renders description preview' do
      description = find('.note-textarea')

      description.native.send_keys('')

      click_button("Preview")

      preview = find('.js-vue-md-preview')

      expect(preview).to have_text('Nothing to preview.')

      click_button("Continue editing")

      description.native.send_keys(':+1: Nice')

      click_button("Preview")

      expect(preview).to have_css('gl-emoji')
      expect(find('#milestone_description', visible: false)).not_to be_visible
    end

    it 'creates milestone with start date' do
      fill_in 'Title', with: 'testing'
      find('#milestone_start_date').click

      page.within(find('.pika-single')) do
        click_button '1'
      end

      click_button 'Create milestone'

      # Clicking the submit button does not wait for the resulting navigation.
      expect(page).to have_current_path(%r{/-/milestones/\d+\z})

      page.within('.milestone-sidebar') do
        expect(find('.start_date')).to have_text(Date.current.at_beginning_of_month.strftime('%b %-d, %Y'))
      end
    end

    it 'description input support autocomplete' do
      description = find('.note-textarea')
      description.native.send_keys('!')

      expect(page).to have_css('.atwho-view')
    end
  end

  context 'with milestones list' do
    context 'when no milestones' do
      it 'renders no milestones text' do
        visit group_milestones_path(group)
        expect(page).to have_text('Use milestones to track issues and merge requests')
      end
    end

    context 'when milestones exists', :js do
      let_it_be(:other_project) { create(:project_empty_repo, group: group) }

      let_it_be_with_reload(:active_project_milestone1) do
        create(
          :milestone,
          project: project,
          state: 'active',
          title: 'v1.0',
          due_date: '2114-08-20',
          description: 'Lorem Ipsum is simply dummy text'
        )
      end

      let_it_be(:active_project_milestone2) { create(:milestone, project: other_project, state: 'active', title: 'v1.1') }
      let_it_be(:closed_project_milestone1) { create(:milestone, project: project, state: 'closed', title: 'v2.0') }
      let_it_be(:closed_project_milestone2) { create(:milestone, project: other_project, state: 'closed', title: 'v2.0') }
      let_it_be(:active_group_milestone) { create(:milestone, group: group, state: 'active', title: 'GL-113') }
      let_it_be(:closed_group_milestone) { create(:milestone, group: group, state: 'closed') }
      let_it_be_with_reload(:issue) do
        create :issue, project: project, assignees: [user], author: user, milestone: active_project_milestone1
      end

      before do
        visit group_milestones_path(group)
      end

      it 'counts milestones correctly' do
        within_testid 'milestones-filter' do
          expect(page).to have_text('Open 3')
          expect(page).to have_text('Closed 3')
          expect(page).to have_text('All 6')
        end
      end

      it 'lists group and project milestones' do
        expect(page).to have_css("#milestone_#{active_group_milestone.id}", count: 1)
        expect(page).to have_css("#milestone_#{active_project_milestone2.id}", count: 1)
      end

      it 'shows milestone detail and supports its edit' do
        page.within(".milestones #milestone_#{active_group_milestone.id}") do
          click_link(active_group_milestone.title)
        end

        find_by_testid('milestone-more-actions-dropdown-toggle').click
        click_link('Edit')

        expect(page).to have_css('.milestone-form')
      end

      it 'shows milestone id' do
        page.within(".milestones #milestone_#{active_group_milestone.id}") do
          click_link(active_group_milestone.title)
        end

        find_by_testid('milestone-more-actions-dropdown-toggle').click

        expect(page).to have_css('[data-testid="copy-milestone-id"]')
        expect(page).to have_text("Copy milestone ID: #{active_group_milestone.id}")
      end

      it 'delete a milestone' do
        page.within(".milestones #milestone_#{active_group_milestone.id}") do
          click_link(active_group_milestone.title)
        end

        find_by_testid('milestone-more-actions-dropdown-toggle').click
        click_button('Delete')

        click_button('Delete milestone')

        expect(page).to have_css('.milestones')
        expect(page).to have_no_css(".milestones #milestone_#{active_group_milestone.id}")
      end

      it 'renders milestones' do
        expect(first('.milestone')).to have_link(
          'v1.0',
          href: project_milestone_path(project, active_project_milestone1)
        )
        expect(first('.milestone')).to have_text('0/1 complete')
        expect(first('.milestone')).to have_text('0%')

        expect(page).to have_text('v1.1')
        expect(page).to have_text('GL-113')
      end
    end
  end

  describe 'milestone tabs', :js do
    context 'for a group milestone' do
      let_it_be(:other_project) { create(:project_empty_repo, group: group) }
      let_it_be(:milestone) { create(:milestone, group: group) }

      let_it_be(:project_label) { create(:label, project: project) }
      let_it_be(:other_project_label) { create(:label, project: other_project) }

      let_it_be(:project_issue) { create(:labeled_issue, project: project, milestone: milestone, labels: [project_label], assignees: [create(:user)]) }
      let_it_be(:other_project_issue) { create(:labeled_issue, project: other_project, milestone: milestone, labels: [other_project_label], assignees: [create(:user)]) }

      let_it_be(:project_mr) { create(:merge_request, source_project: project, milestone: milestone) }
      let_it_be(:other_project_mr) { create(:merge_request, source_project: other_project, milestone: milestone) }

      before do
        visit group_milestone_path(group, milestone)
      end

      it 'renders the issues tab' do
        within('#tab-issues') do
          expect(page).to have_text project_issue.title
          expect(page).to have_text other_project_issue.title
        end
      end

      it 'renders the merge requests tab' do
        within('.js-milestone-tabs') do
          click_link('Merge requests')
        end

        within('#tab-merge-requests') do
          expect(page).to have_text project_mr.title
          expect(page).to have_text other_project_mr.title
        end
      end

      it 'renders the participants tab' do
        within('.js-milestone-tabs') do
          click_link('Participants')
        end

        within('#tab-participants') do
          expect(page).to have_text project_issue.assignees.first.name
          expect(page).to have_text other_project_issue.assignees.first.name
        end
      end

      it 'renders the labels tab' do
        within('.js-milestone-tabs') do
          click_link('Labels')
        end

        within('#tab-labels') do
          expect(page).to have_text project_label.title
          expect(page).to have_text other_project_label.title
        end
      end
    end
  end
end
