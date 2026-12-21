# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Work items > Labels bulk assignment', feature_category: :planning_views do
  include ListboxHelpers

  let_it_be(:user)      { create(:user) }
  let_it_be(:project)   { create(:project) }
  let_it_be(:bug)       { create(:label, project: project, title: 'bug') }
  let_it_be(:feature)   { create(:label, project: project, title: 'feature') }
  let_it_be(:frontend)  { create(:label, project: project, title: 'frontend') }
  let_it_be(:wontfix)   { create(:label, project: project, title: 'wontfix') }
  let_it_be_with_reload(:issue1) { create(:issue, project: project, title: "Issue 1", labels: [frontend]) }
  let_it_be_with_reload(:issue2) { create(:issue, project: project, title: "Issue 2") }

  let(:issue_1_selector) { "#issuable_#{issue1.id}" }
  let(:issue_2_selector) { "#issuable_#{issue2.id}" }

  context 'as an allowed user', :js do
    before_all do
      project.add_maintainer(user)
    end

    before do
      sign_in user
    end

    context 'when bulk assigning' do
      before do
        enable_bulk_update
      end

      context 'with a label' do
        context 'for all issues' do
          before do
            check 'Select all'
            add_labels_with_dropdown ['bug']
            update_issues
          end

          it 'applies the label to all issues' do
            expect(find(issue_1_selector)).to have_text 'bug'
            expect(find(issue_1_selector)).to have_text 'frontend'
            expect(find(issue_2_selector)).to have_text 'bug'
            expect(find(issue_2_selector)).to have_no_text 'frontend'
          end
        end

        context 'for some issues' do
          before do
            check issue1.title
            check issue2.title
            add_labels_with_dropdown ['bug']
            update_issues
          end

          it 'applies the label to the selected issues' do
            expect(find(issue_1_selector)).to have_text 'bug'
            expect(find(issue_1_selector)).to have_text 'frontend'
            expect(find(issue_2_selector)).to have_text 'bug'
            expect(find(issue_2_selector)).to have_no_text 'frontend'
          end
        end

        context 'for an issue' do
          before do
            check issue1.title
            add_labels_with_dropdown ['bug']
            update_issues
          end

          it 'applies the label to the selected issue' do
            expect(find(issue_1_selector)).to have_text 'bug'
            expect(find(issue_1_selector)).to have_text 'frontend'
            expect(find(issue_2_selector)).to have_no_text 'bug'
            expect(find(issue_2_selector)).to have_no_text 'frontend'
          end
        end
      end

      context 'with multiple labels' do
        context 'for all issues' do
          before do
            check 'Select all'
            add_labels_with_dropdown %w[bug feature]
            update_issues
          end

          it 'applies all labels to all issues' do
            expect(find(issue_1_selector)).to have_text 'bug'
            expect(find(issue_1_selector)).to have_text 'feature'
            expect(find(issue_2_selector)).to have_text 'bug'
            expect(find(issue_2_selector)).to have_text 'feature'
          end
        end

        context 'for an issue' do
          before do
            check issue1.title
            add_labels_with_dropdown %w[bug feature]
            update_issues
          end

          it 'applies all labels to the selected issue' do
            expect(find(issue_1_selector)).to have_text 'bug'
            expect(find(issue_1_selector)).to have_text 'feature'
            expect(find(issue_2_selector)).to have_no_text 'bug'
            expect(find(issue_2_selector)).to have_no_text 'feature'
          end
        end
      end
    end

    context 'when assigning a label to all issues and label is present' do
      before do
        issue2.labels << bug
        issue2.labels << feature

        enable_bulk_update
        check 'Select all'
        add_labels_with_dropdown ['bug']
        update_issues
      end

      it 'applies the label to all issues' do
        expect(find(issue_1_selector)).to have_text 'bug'
        expect(find(issue_2_selector)).to have_text 'bug'
      end
    end

    context 'when bulk un-assigning' do
      context 'with all labels from all issues' do
        before do
          issue1.labels << bug
          issue1.labels << feature
          issue2.labels << bug
          issue2.labels << feature

          enable_bulk_update
          check 'Select all'
          remove_labels_with_dropdown %w[bug feature]
          update_issues
        end

        it 'removes all labels from all issues' do
          expect(find(issue_1_selector)).to have_no_text 'bug'
          expect(find(issue_1_selector)).to have_no_text 'feature'
          expect(find(issue_2_selector)).to have_no_text 'bug'
          expect(find(issue_2_selector)).to have_no_text 'feature'
        end
      end

      context 'with a label from an issue' do
        before do
          issue1.labels << bug
          issue2.labels << feature

          enable_bulk_update
          check issue1.title
          remove_labels_with_dropdown ['bug']
          update_issues
        end

        it 'removes the label from the selected issue' do
          expect(find(issue_1_selector)).to have_no_text 'bug'
          expect(find(issue_2_selector)).to have_text 'feature'
        end
      end

      context 'with a label while keeping the other labels' do
        before do
          issue1.labels << bug
          issue1.labels << feature
          issue2.labels << bug
          issue2.labels << feature

          enable_bulk_update
          check issue1.title
          check issue2.title
          remove_labels_with_dropdown ['bug']
          update_issues
        end

        it 'removes only the specified label and keeps the rest' do
          expect(find(issue_1_selector)).to have_no_text 'bug'
          expect(find(issue_1_selector)).to have_text 'feature'
          expect(find(issue_2_selector)).to have_no_text 'bug'
          expect(find(issue_2_selector)).to have_text 'feature'
        end
      end
    end

    context 'when toggling a milestone' do
      let_it_be(:milestone) { create(:milestone, project: project, title: 'First Release') }

      context 'when setting a milestone' do
        before do
          issue1.labels << bug
          issue2.labels << feature
          enable_bulk_update
        end

        it 'keeps labels' do
          expect(find(issue_1_selector)).to have_text 'bug'
          expect(find(issue_2_selector)).to have_text 'feature'

          check 'Select all'

          open_milestone_dropdown(['First Release'])
          update_issues

          expect(find(issue_1_selector)).to have_text 'bug'
          expect(find(issue_1_selector)).to have_text 'First Release'
          expect(find(issue_2_selector)).to have_text 'feature'
          expect(find(issue_2_selector)).to have_text 'First Release'
        end
      end

      context 'when setting a milestone and adding another label' do
        before do
          issue1.labels << bug
          enable_bulk_update
        end

        it 'keeps existing label and new label is present' do
          expect(find(issue_1_selector)).to have_text 'bug'

          check 'Select all'
          open_milestone_dropdown ['First Release']
          add_labels_with_dropdown ['feature']
          update_issues

          expect(find(issue_1_selector)).to have_text 'bug'
          expect(find(issue_1_selector)).to have_text 'feature'
          expect(find(issue_1_selector)).to have_text 'First Release'
          expect(find(issue_2_selector)).to have_text 'feature'
          expect(find(issue_2_selector)).to have_text 'First Release'
        end
      end

      context 'when setting a milestone and removing existing label' do
        before do
          issue1.labels << bug
          issue1.labels << feature
          issue2.labels << feature

          enable_bulk_update
        end

        it 'keeps existing label and new label is present' do
          expect(find(issue_1_selector)).to have_text 'bug'
          expect(find(issue_1_selector)).to have_text 'feature'
          expect(find(issue_2_selector)).to have_text 'feature'

          check 'Select all'

          open_milestone_dropdown ['First Release']
          remove_labels_with_dropdown ['feature']
          update_issues

          expect(find(issue_1_selector)).to have_text 'bug'
          expect(find(issue_1_selector)).to have_no_text 'feature'
          expect(find(issue_1_selector)).to have_text 'First Release'
          expect(find(issue_2_selector)).to have_no_text 'feature'
          expect(find(issue_2_selector)).to have_text 'First Release'
        end
      end

      context 'when unsetting a milestone' do
        before do
          issue1.milestone = milestone
          issue2.milestone = milestone
          issue1.save!
          issue2.save!
          issue1.labels << bug
          issue2.labels << feature

          enable_bulk_update
        end

        it 'keeps labels' do
          expect(find(issue_1_selector)).to have_text 'bug'
          expect(find(issue_1_selector)).to have_text 'First Release'
          expect(find(issue_2_selector)).to have_text 'feature'
          expect(find(issue_2_selector)).to have_text 'First Release'

          check 'Select all'
          open_milestone_dropdown(['No milestone'])
          update_issues

          expect(find(issue_1_selector)).to have_text 'bug'
          expect(find(issue_1_selector)).to have_no_text 'First Release'
          expect(find(issue_2_selector)).to have_text 'feature'
          expect(find(issue_2_selector)).to have_no_text 'First Release'
        end
      end
    end

    context 'when toggling checked issues' do
      before do
        issue1.labels << bug
        enable_bulk_update
      end

      it 'preserves labels when unchecking and rechecking an issue' do
        expect(find(issue_1_selector)).to have_text 'bug'

        check issue1.title
        add_labels_with_dropdown ['feature']
        uncheck issue1.title
        check issue1.title
        update_issues

        expect(find(issue_1_selector)).to have_text 'bug'
        expect(find(issue_1_selector)).to have_text 'feature'
      end
    end

    # Special case https://gitlab.com/gitlab-org/gitlab-foss/issues/24877
    context 'when unmarking a common label' do
      before do
        issue1.labels << bug
        issue1.labels << feature
        issue2.labels << bug

        enable_bulk_update
      end

      it 'applies label from filtered results' do
        check 'Select all'
        remove_labels_with_dropdown ['bug']
        add_labels_with_dropdown ['wontfix']
        update_issues

        first_issue = find(issue_1_selector)
        expect(first_issue).to have_no_text 'bug'
        expect(first_issue).to have_text 'feature'
        expect(first_issue).to have_text 'wontfix'

        second_issue = find(issue_2_selector)
        expect(second_issue).to have_no_text 'bug'
        expect(second_issue).to have_no_text 'feature'
        expect(second_issue).to have_text 'wontfix'
      end
    end
  end

  context 'as a guest' do
    before do
      sign_in user

      visit project_work_items_path(project)
    end

    context 'when bulk label assignment is not allowed' do
      it 'does not show bulk edit controls' do
        expect(page).to have_no_button 'Bulk edit'
        expect(page).to have_no_unchecked_field 'Select all'
        expect(page).to have_no_unchecked_field issue1.title
      end
    end
  end

  def open_milestone_dropdown(items = [])
    click_button 'Select milestone'
    items.map do |item|
      select_listbox_item(item)
    end
  end

  def add_labels_with_dropdown(items = [])
    within_testid('bulk-edit-add-labels') do
      click_button 'Select labels'
      items.map do |item|
        select_listbox_item(item)
      end
      send_keys :escape
    end
  end

  def remove_labels_with_dropdown(items = [])
    within_testid('bulk-edit-remove-labels') do
      click_button 'Select labels'
      items.map do |item|
        select_listbox_item(item)
      end
      send_keys :escape
    end
  end

  def update_issues
    click_button 'Update selected'
  end

  def enable_bulk_update
    visit project_work_items_path(project)

    expect(page).to have_selector(issue_1_selector)
    expect(page).to have_selector(issue_2_selector)

    click_button 'Bulk edit'
  end
end
