# frozen_string_literal: true

require "spec_helper"

RSpec.describe "User views work items", feature_category: :planning_views do
  let_it_be(:user) { create(:user) }

  shared_examples "opens issue from list" do
    it "opens issue" do
      click_link(issue.title)

      expect(page).to have_text(issue.title)
    end
  end

  shared_examples "open issues" do
    context "with open issues" do
      let(:label) { create(:label, project: project, title: "bug") }

      before do
        open_issue1.labels << label

        visit(project_work_items_path(project, state: :opened))
      end

      it "shows open issues" do
        expect(page).to have_text(project.name)
          .and have_text(open_issue1.title)
          .and have_text(open_issue2.title)
          .and have_no_text(closed_issue.title)
          .and have_text(moved_open_issue.title)
          .and have_no_text('New list')
      end

      it "opens issues by label" do
        page.within(".issues-list") do
          click_link(label.title)
        end

        expect(page).to have_text(open_issue1.title)
          .and have_no_text(open_issue2.title)
          .and have_no_text(closed_issue.title)
      end

      include_examples "opens issue from list" do
        let(:issue) { open_issue1 }
      end
    end
  end

  shared_examples "closed issues" do
    context "with closed issues" do
      before do
        visit(project_work_items_path(project, state: :closed))
      end

      it "shows closed issues" do
        expect(page).to have_text(project.name)
          .and have_text(closed_issue.title)
          .and have_no_text(open_issue1.title)
          .and have_no_text(open_issue2.title)
          .and have_no_text(moved_open_issue.title)
          .and have_no_text('New list')
      end

      include_examples "opens issue from list" do
        let(:issue) { closed_issue }
      end
    end
  end

  shared_examples "all issues" do
    context "with all issues" do
      before do
        visit(project_work_items_path(project, state: :all))
      end

      it "shows all issues" do
        expect(page).to have_text(project.name)
          .and have_text(closed_issue.title)
          .and have_text(open_issue1.title)
          .and have_text(open_issue2.title)
          .and have_text(moved_open_issue.title)
          .and have_no_text('CLOSED (MOVED)')
          .and have_no_text('New list')
      end

      include_examples "opens issue from list" do
        let(:issue) { closed_issue }
      end
    end
  end

  %w[internal public].each do |visibility|
    shared_examples "#{visibility} project" do
      context "when project is #{visibility}" do
        let_it_be(:project) { create(:project, :"#{visibility}") }
        let_it_be(:closed_issue) { create(:closed_issue, project: project) }
        let_it_be_with_reload(:open_issue1) { create(:issue, project: project) }
        let_it_be(:open_issue2) { create(:issue, project: project) }
        let_it_be(:moved_open_issue) { create(:issue, project: project, moved_to: create(:issue)) }

        include_examples "open issues"
        include_examples "closed issues"
        include_examples "all issues"
      end
    end
  end

  context "when signed in as developer", :js do
    before do
      project.add_developer(user)
      sign_in(user)
    end

    include_examples "public project"
    include_examples "internal project"
  end

  context "when not signed in", :js do
    include_examples "public project"
  end
end
