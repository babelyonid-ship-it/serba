# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'issuable templates', :js, feature_category: :team_planning do
  include ListboxHelpers
  include ProjectForksHelper

  let(:user) { create(:user) }
  let(:project) { create(:project, :public, :repository) }
  let(:issue_form_location) { '[data-testid="work-item-description-wrapper"]' }

  before do
    project.add_maintainer(user)
    sign_in user
  end

  context 'when user creates an issue using templates' do
    let(:template_content) { 'this is a test "bug" template' }
    let(:longtemplate_content) { %(this\n\n\n\n\nis\n\n\n\n\na\n\n\n\n\nbug\n\n\n\n\ntemplate) }
    let(:issue) { create(:issue, author: user, assignees: [user], project: project) }
    let(:description_addition) { ' appending to description' }

    before do
      project.repository.create_file(
        user,
        '.gitlab/issue_templates/bug.md',
        template_content,
        message: 'added issue template',
        branch_name: 'master')
      project.repository.create_file(
        user,
        '.gitlab/issue_templates/test.md',
        longtemplate_content,
        message: 'added issue template',
        branch_name: 'master')
      visit project_issue_path project, issue

      click_button 'Edit', match: :first
      fill_in 'Title', with: 'test issue title'
    end

    it 'user selects "bug" template' do
      click_button 'Choose a template'
      select_listbox_item 'bug'
      wait_for_requests
      assert_template(page_part: issue_form_location)
      save_changes
    end

    it 'user selects "bug" template and then "no template"' do
      click_button 'Choose a template'
      select_listbox_item 'bug'
      wait_for_requests
      click_button 'bug'
      click_button 'No template'
      assert_template(expected_content: '', page_part: issue_form_location)
      save_changes('')
    end

    it 'user selects "bug" template, edits description and then selects "reset template"' do
      click_button 'Choose a template'
      select_listbox_item 'bug'
      wait_for_requests
      find_field('Description').send_keys(description_addition)
      assert_template(expected_content: template_content + description_addition, page_part: issue_form_location)
      click_button 'bug'
      click_button 'Reset template'
      assert_template(page_part: issue_form_location)
      save_changes
    end
  end

  context 'when user creates an issue template using issuable_template query param' do
    let(:template_content) { 'this is a test "bug" template' }

    before do
      project.repository.create_file(
        user,
        '.gitlab/issue_templates/bug.md',
        template_content,
        message: 'added issue template',
        branch_name: 'master')
    end

    it 'applies correctly in the rich text editor' do
      visit new_project_issue_path(project, { issuable_template: 'bug' })

      assert_template(page_part: issue_form_location)
    end
  end

  context 'when the project has more templates than the first page of results' do
    # Production pages 100 templates at a time. A page of 2 still spills past
    # the first page with three templates, instead of committing 101. Only the
    # templates field is capped, so the work item types list stays whole.
    let(:page_size) { 2 }
    let(:template_names) { (1..(page_size + 1)).map { |i| format('template_%03d', i) } }
    let(:last_template) { template_names.last }
    let(:template_content) { "#{last_template} content" }

    before do
      templates_field = Types::NamespaceType.fields['workItemDescriptionTemplates']
      allow(templates_field).to receive_messages(has_max_page_size?: true, max_page_size: page_size)

      project.repository.commit_files(
        user,
        branch_name: 'master',
        message: 'added issue templates',
        actions: template_names.map do |name|
          { action: :create, file_path: ".gitlab/issue_templates/#{name}.md", content: "#{name} content" }
        end
      )
    end

    it 'finds and applies a template past the first page by searching for it', :aggregate_failures do
      visit new_project_issue_path(project)

      expect(page).to have_css('h1', text: 'New issue')

      click_button 'Choose a template'
      within_testid('template-dropdown') do
        expect(page).to have_text("Showing #{page_size} templates. Search to find more.")

        fill_in 'Search', with: last_template
        select_listbox_item last_template
      end

      assert_template(page_part: issue_form_location)
    end

    it 'applies a template past the first page from the description_template query param' do
      visit new_project_issue_path(project, { description_template: last_template })

      assert_template(page_part: issue_form_location)
    end
  end

  context 'when user creates an issue using templates, with a prior description' do
    let(:prior_description) { 'test issue description' }
    let(:template_content) { 'this is a test "bug" template' }
    let(:issue) { create(:issue, author: user, assignees: [user], project: project) }

    before do
      project.repository.create_file(
        user,
        '.gitlab/issue_templates/bug.md',
        template_content,
        message: 'added issue template',
        branch_name: 'master')
      visit project_issue_path project, issue

      click_button 'Edit', match: :first
      fill_in 'Title', with: 'test issue title'
      fill_in 'Description', with: prior_description
    end

    it 'user selects "bug" template' do
      click_button 'Choose a template'
      select_listbox_item 'bug'
      wait_for_requests

      expect(page).to have_css('.gl-alert-warning', text: 'Applying a template will replace the existing description. Any changes you have made will be lost.')

      click_button 'Apply template'

      assert_template(page_part: issue_form_location)
      save_changes
    end
  end

  context 'when user creates an issue with a default template from the repo' do
    let(:template_content) { 'this is the default template' }

    before do
      project.repository.create_file(
        user,
        '.gitlab/issue_templates/default.md',
        template_content,
        message: 'added default issue template',
        branch_name: 'master'
      )
    end

    it 'does not overwrite autosaved description' do
      visit new_project_issue_path project

      assert_template(page_part: issue_form_location) # default template is loaded the first time

      fill_in 'Description', with: 'my own description'

      visit new_project_issue_path project

      assert_template(expected_content: 'my own description', page_part: issue_form_location)
    end
  end

  context 'when user applies template to a merge request' do
    let(:template_content) { 'this is a test "feature-proposal" template' }
    let(:bug_template_content) { 'this is merge request bug template' }
    let(:template_override_warning) { 'Applying a template will replace the existing description.' }
    let(:updated_description) { 'updated merge request description' }
    let(:merge_request) { create(:merge_request, source_project: project) }

    before do
      project.repository.create_file(
        user,
        '.gitlab/merge_request_templates/feature-proposal.md',
        template_content,
        message: 'added merge request template',
        branch_name: 'master')
      project.repository.create_file(
        user,
        '.gitlab/merge_request_templates/bug.md',
        bug_template_content,
        message: 'added merge request bug template',
        branch_name: 'master')
    end

    context 'when creating merge request' do
      before do
        visit project_new_merge_request_path(project, merge_request: { source_branch: 'feature' })
      end

      it 'user selects "feature-proposal" template' do
        select_template 'feature-proposal'
        click_button 'Apply template'
        wait_for_requests
        click_button 'Create merge request'
        wait_for_requests
        expect(find('.description')).to have_text template_content
      end
    end

    context 'when editing merge request' do
      before do
        visit edit_project_merge_request_path project, merge_request
        fill_in :'merge_request[title]', with: 'test merge request title'
      end

      it 'user selects "feature-proposal" template for existing merge request' do
        select_template 'feature-proposal'
        wait_for_requests
        assert_template
        save_changes
      end

      context 'when changing template' do
        before do
          select_template 'bug'
          wait_for_requests
          fill_in :'merge_request[description]', with: updated_description
          select_template 'feature-proposal'
          expect(page).to have_text template_override_warning
        end

        it 'user selects "bug" template, then updates description, then selects "feature-proposal" template, then cancels template change' do
          page.find('.js-template-warning .js-close-btn.js-cancel-btn').click

          expect(page).to have_field('Description', with: updated_description)
          expect(page).to have_no_text template_override_warning
        end

        it 'user selects "bug" template, then updates description, then selects "feature-proposal" template, then dismiss the template warning' do
          page.find('.js-template-warning .js-close-btn.js-dismiss-btn').click

          expect(page).to have_field('Description', with: updated_description)
          expect(page).to have_no_text template_override_warning
        end

        it 'user selects "bug" template, then updates description, then selects "feature-proposal" template, then applies template change' do
          page.find('.js-template-warning .js-override-template').click
          wait_for_requests
          assert_template
        end
      end
    end
  end

  context 'when user creates a merge request from a forked project using templates' do
    let(:template_content) { 'this is a test "feature-proposal" template' }
    let(:fork_user) { create(:user) }
    let(:forked_project) { fork_project(project, fork_user, repository: true) }
    let(:merge_request) { create(:merge_request, source_project: forked_project, target_project: project) }

    before do
      sign_out(:user)

      project.add_developer(fork_user)

      sign_in(fork_user)

      project.repository.create_file(
        fork_user,
        '.gitlab/merge_request_templates/feature-proposal.md',
        template_content,
        message: 'added merge request template',
        branch_name: 'master')
      visit edit_project_merge_request_path project, merge_request
      fill_in :'merge_request[title]', with: 'test merge request title'
    end

    context 'with feature proposal template' do
      context 'when template exists in target project' do
        it 'user selects template' do
          select_template 'feature-proposal'
          wait_for_requests
          assert_template
          save_changes
        end
      end
    end
  end

  def assert_template(expected_content: template_content, page_part: '#content-body')
    page.within(page_part) do
      expect(page).to have_field('Description', with: expected_content)
    end
  end

  def save_changes(expected_content = template_content)
    click_button "Save changes"
    expect(page).to have_text expected_content
  end

  def select_template(name)
    find('.js-issuable-selector').click

    find('.js-issuable-selector-wrap .dropdown-content a', text: name, match: :first).click
  end

  def select_option(name)
    find('.js-issuable-selector').click

    find('.js-issuable-selector-wrap .dropdown-footer-list a', text: name, match: :first).click
  end
end
