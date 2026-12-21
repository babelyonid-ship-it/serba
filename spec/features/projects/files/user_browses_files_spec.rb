# frozen_string_literal: true

require "spec_helper"

RSpec.describe "User browses files", :js, feature_category: :source_code_management do
  include RepoHelpers
  include ListboxHelpers

  let_it_be(:project) { create(:project, :repository) }
  let(:tree_path_root_ref) { project_tree_path(project, project.repository.root_ref) }
  let(:user) { project.first_owner }

  before do
    sign_in(user)
  end

  it "shows last commit for current directory", :js do
    visit(tree_path_root_ref)

    within_testid('file-tree-table') { click_link("files") }

    last_commit = project.repository.last_commit_for_path(project.default_branch, "files")

    page.within(".commit-detail") do
      expect(page).to have_text(last_commit.short_id).and have_text(last_commit.author_name)
    end
  end

  describe 'last commit query' do
    where(:path, :params) do
      [
        ['', {}],
        ['', { ref_type: 'heads' }],
        ['files/ruby', {}],
        ['files/ruby', { ref_type: 'heads' }]
      ]
    end

    with_them do
      it 'renders from the startup call without sending its own' do
        allow(GitlabSchema).to receive(:execute).and_call_original

        visit(project_tree_path(project, File.join(project.repository.root_ref, path), **params))

        expect(page).to have_css('.commit-detail')
        expect(GitlabSchema).to have_received(:execute).with(a_string_including('query pathLastCommit('), any_args).once
      end
    end
  end

  context "when browsing a branch", :js do
    before do
      visit(tree_path_root_ref)
    end

    it "shows files from a repository" do
      expect(page).to have_text("VERSION")
                 .and have_text(".gitignore")
                 .and have_text("LICENSE")
    end

    it "copies permalink URL" do
      within_testid('file-tree-table') { click_link(".gitignore") }
      click_button("File actions")
      click_button("Copy permalink")

      expect(page).to have_text("Permalink copied to clipboard.")
    end
  end

  context "when browsing the `markdown` branch", :js do
    context "when browsing the root" do
      before do
        visit(project_tree_path(project, "markdown"))
      end

      it "copies permalink URL" do
        within_testid('file-tree-table') { click_link(".gitignore") }
        click_button("File actions")
        click_button("Copy permalink")

        expect(page).to have_text("Permalink copied to clipboard.")
      end

      it "shows correct files and links" do
        expect(page).to have_current_path(project_tree_path(project, "markdown"), ignore_query: true)
        expect(page).to have_text("README.md")
          .and have_text("CHANGELOG")
          .and have_text("Welcome to GitLab GitLab is a free project and repository management application")
          .and have_link("GitLab API doc")
          .and have_link("GitLab API website")
          .and have_link("Rake tasks")
          .and have_link("backup and restore procedure")
          .and have_link("GitLab API doc directory")
          .and have_link("Maintenance")
          .and have_header_with_correct_id_and_link(2, "Application details", "application-details")
          .and have_link("empty", href: "")
          .and have_link("#id", href: "#id")
          .and have_link("/#id", href: project_blob_path(project, "markdown/README.md", anchor: "id"))
          .and have_link("README.md#id", href: project_blob_path(project, "markdown/README.md", anchor: "id"))
          .and have_link("d/README.md#id", href: project_blob_path(project, "markdown/db/README.md", anchor: "id"))
      end

      it "shows correct content of directory" do
        click_link("GitLab API doc directory")

        expect(page).to have_current_path(project_tree_path(project, "markdown/doc/api"), ignore_query: true)
        expect(page).to have_text("README.md").and have_text("users.md")

        # The last-commit header, per-row commit data and the README edit button load
        # separately and each moves the README links as it lands
        expect(page).to have_css('.commit-detail')
        within_testid('file-tree-table') { expect(page).to have_css('.tree-commit-link', count: 2) }
        expect(page).to have_link('Edit file')

        click_link("Users")

        expect(page).to have_current_path(project_blob_path(project, "markdown/doc/api/users.md"), ignore_query: true)
        expect(page).to have_text("List users").and have_text("Get a list of users.")
      end
    end

    context "when browsing a markdown file" do
      it "follows a relative link to a file" do
        visit(project_blob_path(project, "markdown/doc/api/README.md"))

        expect(page).to have_text("All API requests require authentication")
          .and have_header_with_correct_id_and_link(1, "GitLab API", "gitlab-api")

        expect(page).to have_css('.commit-detail')
        within('.md') { click_link("Users") }

        expect(page).to have_current_path(project_blob_path(project, "markdown/doc/api/users.md"), ignore_query: true)
        expect(page).to have_text("Get a list of users.")
          .and have_header_with_correct_id_and_link(2, "List users", "list-users")
      end

      it "follows a relative link to a directory" do
        visit(project_blob_path(project, "markdown/README.md"))

        expect(page).to have_header_with_correct_id_and_link(2, "Application details", "application-details")

        expect(page).to have_css('.commit-detail')
        within('.md') { click_link("Rake tasks") }

        expect(page).to have_current_path(project_tree_path(project, "markdown/doc/raketasks"), ignore_query: true)
        within_testid('file-tree-table') do
          expect(page).to have_text("backup_restore.md").and have_text("maintenance.md")
        end
      end
    end
  end

  context 'when commit message has markdown', :js do
    before do
      project.repository.create_file(user, 'index', 'test', message: ':star: testing', branch_name: 'master')

      visit(project_tree_path(project, "master"))
    end

    it 'renders emojis' do
      expect(page).to have_css('gl-emoji', count: 2)
    end
  end

  context "when browsing a `improve/awesome` branch", :js do
    before do
      visit(project_tree_path(project, "improve/awesome"))
    end

    it "shows files from a repository" do
      expect(page).to have_text("VERSION")
        .and have_text(".gitignore")
        .and have_text("LICENSE")

      within_testid('file-tree-table') { click_link("files") }

      page.within('.repo-breadcrumb') do
        expect(page).to have_link('files')
      end

      within_testid('file-tree-table') { click_link("html") }

      page.within('.repo-breadcrumb') do
        expect(page).to have_link('html')
      end

      expect(page).to have_link('500.html')
    end
  end

  context "when browsing a `Ääh-test-utf-8` branch", :js do
    before do
      project.repository.create_branch('Ääh-test-utf-8', project.repository.root_ref)
      visit(project_tree_path(project, "Ääh-test-utf-8"))
    end

    it "shows files from a repository" do
      expect(page).to have_text("VERSION")
        .and have_text(".gitignore")
        .and have_text("LICENSE")

      within_testid('file-tree-table') { click_link("files") }

      page.within('.repo-breadcrumb') do
        expect(page).to have_link('files')
      end

      within_testid('file-tree-table') { click_link("html") }

      page.within('.repo-breadcrumb') do
        expect(page).to have_link('html')
      end

      expect(page).to have_link('500.html')
    end
  end

  context "when browsing a `test-#` branch", :js do
    before do
      project.repository.create_branch('test-#', project.repository.root_ref)
      visit(project_tree_path(project, "test-#"))
    end

    it "shows files from a repository" do
      expect(page).to have_text("VERSION")
        .and have_text(".gitignore")
        .and have_text("LICENSE")

      within_testid('file-tree-table') { click_link("files") }

      page.within('.repo-breadcrumb') do
        expect(page).to have_link('files')
      end

      within_testid('file-tree-table') { click_link("html") }

      page.within('.repo-breadcrumb') do
        expect(page).to have_link('html')
      end

      expect(page).to have_link('500.html')
    end
  end

  context "when browsing a specific ref", :js do
    let(:ref) { project_tree_path(project, "6d39438") }

    ref_selector = '.ref-selector'

    before do
      visit(ref)
    end

    it "shows files from a repository for `6d39438`" do
      expect(page).to have_current_path(ref, ignore_query: true)
      expect(page).to have_text(".gitignore").and have_text("LICENSE")
    end

    it "shows files from a repository with apostrophe in its name" do
      ref_name = 'fix'

      find(ref_selector).click
      wait_for_requests

      filter_by(ref_name)

      expect(find(ref_selector)).to have_text(ref_name)

      visit(project_tree_path(project, ref_name))

      expect(page).to have_no_css(".tree-commit .animation-container")
    end

    it "shows the code with a leading dot in the directory" do
      ref_name = 'fix'

      find(ref_selector).click
      wait_for_requests

      filter_by(ref_name)

      visit(project_tree_path(project, "fix/.testdir"))

      expect(page).to have_no_css(".tree-commit .animation-container")
    end
  end

  context "when browsing a file content", :js do
    before do
      visit(tree_path_root_ref)
      wait_for_requests

      within_testid('file-tree-table') { click_link(".gitignore") }
    end

    it "shows a file content" do
      expect(page).to have_text("*.rbc")
    end

    it "is possible to blame" do
      click_button("Blame")
      wait_for_requests

      expect(page).to have_text("*.rb")
                 .and have_text("Initial commit")
                 .and have_text("Ignore DS files")

      previous_commit_link = find_by_testid('blame-commit-info', text: "Ignore DS files")
        .find("[aria-label='View blame prior to this change']")
      previous_commit_link.click
      wait_for_requests

      expect(page).to have_text("*.rb").and have_text("Initial commit")
      expect(page).to have_no_text("Ignore DS files")
    end
  end

  context "when browsing a file with pathspec characters" do
    let(:filename) { ':wq' }

    before do
      create_file_in_repo(project, 'master', 'master', filename, 'Test file')
      path = File.join('master', filename)

      visit(project_blob_path(project, path))
      wait_for_requests
    end

    it "shows raw file content in a new tab" do
      new_tab = window_opened_by { click_link 'Open raw' }

      within_window new_tab do
        expect(page).to have_text("Test file")
      end
    end
  end

  context "when browsing a raw file" do
    before do
      visit(tree_path_root_ref)
      wait_for_requests

      within_testid('file-tree-table') { click_link(".gitignore") }
      wait_for_requests
    end

    it "shows raw file content in a new tab" do
      new_tab = window_opened_by { click_link 'Open raw' }

      within_window new_tab do
        expect(page).to have_text("*.rbc")
      end
    end
  end

  def filter_by(filter_text)
    send_keys filter_text

    wait_for_requests

    select_listbox_item filter_text
  end
end
