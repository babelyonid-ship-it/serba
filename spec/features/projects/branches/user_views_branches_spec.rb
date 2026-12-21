# frozen_string_literal: true

require "spec_helper"

RSpec.describe "User views branches", :js, feature_category: :source_code_management do
  let_it_be_with_reload(:project) { create(:project, :repository) }
  let_it_be(:user) { project.first_owner }

  before do
    sign_in(user)
  end

  context 'when project has default settings' do
    before do
      visit project_branches_path(project)
    end

    it 'renders the breadcrumbs' do
      within_testid('breadcrumb-links') do
        expect(page).to have_text("#{project.creator.name} #{project.name} Branches")

        expect(page).to have_link(project.creator.name, href: user_path(project.creator))
        expect(page).to have_link(project.name, href: project_path(project))
        expect(page).to have_link('Branches', href: project_branches_path(project))
      end
    end
  end

  context "for all branches" do
    before do
      visit(project_branches_path(project))
    end

    describe 'default branch' do
      before do
        search_branches('master')
      end

      it "shows the default branch" do
        expect(page).to have_text("Branches").and have_text("master")

        expect(page.all(".graph-side")).to all(have_text(/\d+/))
      end

      it "does not show the \"More actions\" dropdown" do
        expect(page).to have_no_testid('branch-more-actions')
      end

      it "passes axe automated accessibility testing" do
        expect(page).to be_axe_clean.within('#content-body')
      end
    end

    describe 'non-default branch' do
      before do
        search_branches('feature')
      end

      it "shows the branches" do
        expect(page).to have_text("Branches").and have_text("feature")

        expect(page.all(".graph-side")).to all(have_text(/\d+/))
      end

      it "shows the \"More actions\" dropdown" do
        expect(page).to have_button('More actions')
      end

      it "passes axe automated accessibility testing" do
        expect(page).to be_axe_clean.within('#content-body')
      end
    end
  end

  context "for protected branches" do
    let_it_be_with_reload(:protected_branch) { create(:protected_branch, project: project) }

    before do
      visit(project_protected_branches_path(project))
    end

    it "shows branches" do
      page.within(".protected-branches-list") do
        expect(page).to have_text(protected_branch.name).and have_no_text("master")
      end
    end
  end

  def search_branches(query)
    branch_search = find('input[data-testid="branch-search"]')
    branch_search.set(query)
    branch_search.native.send_keys(:enter)
  end
end
