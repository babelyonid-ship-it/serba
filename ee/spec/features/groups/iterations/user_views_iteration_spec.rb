# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'User views iteration', :js, feature_category: :team_planning do
  include Features::IterationHelpers

  let_it_be(:now) { Time.zone.now }
  let_it_be(:group) { create(:group) }
  let_it_be(:sub_group) { create(:group, :private, parent: group) }
  let_it_be_with_reload(:project) { create(:project, group: group) }
  let_it_be(:sub_project) { create(:project, group: sub_group) }
  let_it_be_with_reload(:user) { create(:group_member, :maintainer, user: create(:user), group: group).user }
  let_it_be(:guest_user) { create(:group_member, :guest, user: create(:user), group: group).user }
  let_it_be(:manual_cadence) { build(:iterations_cadence, group: group, automatic: false).tap { |cadence| cadence.save!(validate: false) } }
  let_it_be(:other_iteration) { create(:iteration, :with_due_date, iterations_cadence: manual_cadence, title: 'Wrong Iteration', start_date: 1.week.ago) }
  let_it_be_with_reload(:iteration) { create(:iteration, :with_due_date, iterations_cadence: manual_cadence, title: 'Correct Iteration', description: 'iteration description', start_date: Date.current) }
  let_it_be(:sub_group_iteration) { create(:iteration, iterations_cadence: create(:iterations_cadence, group: sub_group)) }
  let_it_be_with_reload(:label1) { create(:label, project: project) }
  let_it_be(:issue) { create(:issue, project: project, iteration: iteration, labels: [label1]) }
  let_it_be_with_reload(:assigned_issue) { create(:issue, project: project, iteration: iteration, assignees: [user], labels: [label1]) }
  let_it_be(:closed_issue) { create(:closed_issue, project: project, iteration: iteration) }
  let_it_be(:sub_group_issue) { create(:issue, project: sub_project, iteration: iteration) }
  let_it_be(:other_iteration_issue) { create(:issue, project: project, iteration: other_iteration) }

  context 'with license', :js do
    before do
      stub_licensed_features(iterations: true)
    end

    shared_examples 'shows iteration info' do
      it 'shows iteration info' do
        aggregate_failures 'expect Iterations highlighted on left sidebar' do
          within_testid('super-sidebar') do
            expect(page).to have_css('a[aria-current="page"]', text: 'Iterations')
          end
        end

        aggregate_failures 'expect title, description, and dates' do
          expect(page).to have_text(iteration.title)
          expect(page).to have_text(iteration.description)
          expect(page).to have_text(iteration_period(iteration, use_thin_space: false))
        end

        aggregate_failures 'expect summary information' do
          expect(page).to have_text("Completed 25%")
          expect(page).to have_text("Incomplete 25%")
          expect(page).to have_text("Unstarted 50%")
        end

        aggregate_failures 'expect burnup and burndown charts' do
          expect(page).to have_text('Burndown chart')
          expect(page).to have_text('Burnup chart')
        end

        aggregate_failures 'expect list of assigned issues' do
          expect(page).to have_text(issue.title)
          expect(page).to have_text(assigned_issue.title)
          expect(page).to have_text(closed_issue.title)
          expect(page).to have_text(sub_group_issue.title)
          expect(page).to have_no_text(other_iteration_issue.title)
        end
      end
    end

    context 'when user has edit permissions' do
      let(:current_user) { user }

      before do
        sign_in(current_user)

        visit_iteration(iteration)
      end

      it 'shows iteration cadence title in the breadcrumb' do
        within_testid('breadcrumb-links') do
          expect(page).to have_text(manual_cadence.title)
        end
      end

      it_behaves_like 'shows iteration info'

      context 'when iteration cadence is manually scheduled' do
        it 'can delete iteration' do
          click_button 'Actions'
          click_button 'Delete'
          page.within '.gl-modal' do
            click_button 'Delete'
          end

          wait_for_requests

          click_button manual_cadence.title

          expect(page).to have_no_text(iteration_period(iteration, use_thin_space: false))
        end
      end

      context 'when iteration cadence is automatically scheduled' do
        let_it_be(:auto_cadence) { create(:iterations_cadence, group: group) }
        let_it_be_with_reload(:iteration) { create(:iteration, iterations_cadence: auto_cadence, description: 'iteration description', start_date: Date.current) }

        it 'cannot delete iteration' do
          click_button 'Actions'
          expect(page).to have_no_button('Delete')
        end
      end
    end

    context 'when user does not have edit permissions' do
      let(:current_user) { guest_user }

      before do
        sign_in(current_user)

        visit_iteration(iteration)
      end

      it_behaves_like 'shows iteration info'

      context 'when iteration cadence is manually scheduled' do
        it 'cannot edit iteration' do
          expect(page).to have_no_button('Actions')
        end
      end
    end

    context 'when grouping by label' do
      before do
        sign_in(user)

        visit_iteration(iteration)
      end

      it_behaves_like 'iteration report group by label'
    end
  end

  context 'without license' do
    before do
      stub_licensed_features(iterations: false)
      sign_in(user)
    end

    it 'shows page not found' do
      visit_iteration(iteration)

      expect(page).to have_title('Not Found')
      expect(page).to have_text('Page not found')
    end
  end

  def visit_iteration(iteration)
    cadence = iteration.iterations_cadence
    visit group_iteration_cadence_iteration_path(cadence.group, iteration_cadence_id: cadence.id, id: iteration.id)

    wait_for_requests
  end
end
