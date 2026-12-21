# frozen_string_literal: true

require 'spec_helper'

# Flaky spec warning: the queries in this file routinely exceed the defined GraphQL query limit of 100.
# Until those queries are optimized, we need to disable query limit checking in order for these tests
# to pass consistently. Note that removing the disabling code can lead to flaky failures locally and in CI.
#
# In addition, it seems as though the use of `let_it_be` might be causing some of the
# flakiness, as discussed in https://github.com/test-prof/test-prof/blob/master/docs/recipes/let_it_be.md#modifiers.
# `reload: true` has been added to all `let_it_be` statements.
#
# See:
# - https://gitlab.com/gitlab-org/gitlab/-/issues/323426
# - https://gitlab.com/gitlab-org/gitlab/-/merge_requests/56458#note_535900110
# - https://gitlab.com/gitlab-org/gitlab/-/merge_requests/102719
# - https://gitlab.com/gitlab-org/gitlab/-/merge_requests/105849
# - https://gitlab.com/gitlab-org/quality/test-failure-issues/-/issues/9301
#
RSpec.describe 'Project issue boards', :js, feature_category: :planning_views do
  include MobileHelpers
  include BoardHelpers
  include GlFilteredSearchHelpers

  let_it_be_with_reload(:group)   { create(:group, :nested) }
  let_it_be_with_reload(:project) { create(:project, :public, namespace: group) }
  let_it_be_with_reload(:board)   { create(:board, project: project) }
  let_it_be_with_reload(:user)    { create(:user) }
  let_it_be_with_reload(:user2)   { create(:user) }

  context 'with signed in user' do
    before_all do
      project.add_maintainer(user)
      project.add_maintainer(user2)
    end

    before do
      sign_in(user)
    end

    context 'without lists' do
      before do
        visit_project_board(project, board)
      end

      it 'creates default lists and shows the focus mode button', :aggregate_failures do
        lists = %w[Open Closed]

        wait_for_requests

        expect(page).to have_css('.board', count: 2)

        page.all('.board').each_with_index do |list, i|
          expect(list.find('.board-title')).to have_text(lists[i])
        end

        expect(page).to have_button('Toggle focus mode')
      end
    end

    context 'with lists' do
      let_it_be_with_reload(:milestone) { create(:milestone, project: project) }

      let_it_be_with_reload(:planning)    { create(:label, project: project, name: 'Planning', description: 'Test') }
      let_it_be_with_reload(:development) { create(:label, project: project, name: 'Development') }
      let_it_be_with_reload(:testing)     { create(:label, project: project, name: 'Testing') }
      let_it_be_with_reload(:bug)         { create(:label, project: project, name: 'Bug') }
      let_it_be_with_reload(:backlog)     { create(:label, project: project, name: 'Backlog') }
      let_it_be_with_reload(:closed)      { create(:label, project: project, name: 'Closed') }
      let_it_be_with_reload(:accepting)   { create(:label, project: project, name: 'Accepting Merge Requests') }
      let_it_be_with_reload(:a_plus)      { create(:label, project: project, name: 'A+') }
      let_it_be_with_reload(:list1)       { create(:list, board: board, label: planning, position: 0) }
      let_it_be_with_reload(:list2)       { create(:list, board: board, label: development, position: 1) }

      let_it_be_with_reload(:confidential_issue) { create(:labeled_issue, :confidential, project: project, author: user, labels: [planning], relative_position: 9) }
      let_it_be_with_reload(:issue1) { create(:labeled_issue, project: project, title: 'aaa', description: '111', assignees: [user], labels: [planning], relative_position: 8) }
      let_it_be_with_reload(:issue2) { create(:labeled_issue, project: project, title: 'bbb', description: '222', author: user2, labels: [planning], relative_position: 7) }
      let_it_be_with_reload(:issue3) { create(:labeled_issue, project: project, title: 'ccc', description: '333', labels: [planning], relative_position: 6) }
      let_it_be_with_reload(:issue4) { create(:labeled_issue, project: project, title: 'ddd', description: '444', labels: [planning], relative_position: 5) }
      let_it_be_with_reload(:issue5) { create(:labeled_issue, project: project, title: 'eee', description: '555', labels: [planning], milestone: milestone, relative_position: 4) }
      let_it_be_with_reload(:issue6) { create(:labeled_issue, project: project, title: 'fff', description: '666', labels: [planning, development], relative_position: 3) }
      let_it_be_with_reload(:issue7) { create(:labeled_issue, project: project, title: 'ggg', description: '777', labels: [development], relative_position: 2) }
      let_it_be_with_reload(:issue8) { create(:closed_issue, project: project, title: 'hhh', description: '888') }
      let_it_be_with_reload(:issue9) { create(:labeled_issue, project: project, title: 'iii', description: '999', labels: [planning, testing, bug, accepting], relative_position: 1) }
      let_it_be_with_reload(:issue10) { create(:labeled_issue, project: project, title: 'issue +', description: 'A+ great issue', labels: [a_plus]) }

      before do
        visit_project_board_path_without_query_limit(project, board)
      end

      it 'shows issues in lists with their assignees', :aggregate_failures do
        wait_for_board_cards(2, 8)
        wait_for_board_cards(3, 2)

        page.within(all('[data-testid="board-list"]')[1]) do
          expect(page).to have_css('.gl-avatar', count: 1)
        end
      end

      it 'search closed list' do
        set_filter_and_search_by_token_value(issue8.title)

        wait_for_requests

        expect(all('[data-testid="board-list"]')[1]).to have_css('.board-card', count: 0)
        expect(all('[data-testid="board-list"]')[2]).to have_css('.board-card', count: 0)
        expect(all('[data-testid="board-list"]')[3]).to have_css('.board-card', count: 1)
      end

      it 'search list' do
        set_filter_and_search_by_token_value(issue5.title)

        wait_for_requests

        expect(all('[data-testid="board-list"]')[1]).to have_css('.board-card', count: 1)
        expect(all('[data-testid="board-list"]')[2]).to have_css('.board-card', count: 0)
        expect(all('[data-testid="board-list"]')[3]).to have_css('.board-card', count: 0)
      end

      it 'allows user to delete board' do
        remove_list

        wait_for_requests

        expect(page).to have_css('.board', count: 3)
      end

      it 'infinite scrolls list', quarantine: 'https://gitlab.com/gitlab-org/quality/test-failure-issues/-/issues/3761' do
        # Use small height to avoid automatic loading via GlIntersectionObserver
        page.driver.browser.manage.window.resize_to(400, 400)

        create_list(:labeled_issue, 13, project: project, labels: [planning])

        visit_project_board_path_without_query_limit(project, board)

        page.within(all('[data-testid="board-list"]')[1]) do
          expect(page.find('.board-header')).to have_text('21')
          expect(page).to have_css('.board-card', count: 10)
          expect(page).to have_text('Showing 10 of 21 issues')

          find('.board .board-list')

          inspect_requests(inject_headers: { 'X-GITLAB-DISABLE-SQL-QUERY-LIMIT' => 'https://gitlab.com/gitlab-org/gitlab/-/issues/323426' }) do
            evaluate_script("[...document.querySelectorAll('[data-testid=\"board-list\"]:nth-child(2) .board-list [data-testid=\"board-card-gl-io\"]')].pop().scrollIntoView()")
          end

          expect(page).to have_css('.board-card', count: 20)
          expect(page).to have_text('Showing 20 of 21 issues')

          find('.board .board-list')

          inspect_requests(inject_headers: { 'X-GITLAB-DISABLE-SQL-QUERY-LIMIT' => 'https://gitlab.com/gitlab-org/gitlab/-/issues/323426' }) do
            evaluate_script("[...document.querySelectorAll('[data-testid=\"board-list\"]:nth-child(2) .board-list [data-testid=\"board-card-gl-io\"]')].pop().scrollIntoView()")
          end

          expect(page).to have_css('.board-card', count: 21)
          expect(page).to have_text('Showing all issues')
        end
      end

      context 'for closed list' do
        it 'moves issue to closed',
          quarantine: 'https://gitlab.com/gitlab-org/quality/test-failure-issues/-/issues/9301' do
          drag(list_from_index: 1, list_to_index: 3)

          wait_for_board_cards(2, 7)
          wait_for_board_cards(3, 2)
          wait_for_board_cards(4, 2)

          expect(all('[data-testid="board-list"]')[1]).to have_no_text(issue9.title)
          expect(all('[data-testid="board-list"]')[3]).to have_css('.board-card', count: 2)
          expect(all('[data-testid="board-list"]')[3]).to have_text(issue9.title)
          expect(all('[data-testid="board-list"]')[3]).to have_no_text(planning.title)
        end
      end

      context 'when reordering lists' do
        it 'changes position of list' do
          headers = all('.board-header')
          from_item = headers.at(2)
          to_item = headers.at(1)
          from_item.drag_to(to_item)

          expect(all('[data-testid="board-list"]')[1]).to have_text(development.title)
          expect(all('[data-testid="board-list"]')[2]).to have_text(planning.title)

          # Make sure list positions are preserved after a reload
          visit_project_board_path_without_query_limit(project, board)

          expect(all('[data-testid="board-list"]')[1]).to have_text(development.title)
          expect(all('[data-testid="board-list"]')[2]).to have_text(planning.title)
        end

        context 'without backlog and closed lists' do
          let_it_be_with_reload(:board) { create(:board, project: project, hide_backlog_list: true, hide_closed_list: true) }
          let_it_be_with_reload(:list1) { create(:list, board: board, label: planning, position: 0) }
          let_it_be_with_reload(:list2) { create(:list, board: board, label: development, position: 1) }

          it 'changes position of list' do
            headers = all('.board-header')
            from_item = headers.at(0)
            to_item = headers.at(1)
            from_item.drag_to(to_item)

            wait_for_all_requests

            expect(first('[data-testid="board-list"]')).to have_text(development.title)
            expect(all('[data-testid="board-list"]')[1]).to have_text(planning.title)

            visit_project_board_path_without_query_limit(project, board)

            expect(first('[data-testid="board-list"]')).to have_text(development.title)
            expect(all('[data-testid="board-list"]')[1]).to have_text(planning.title)
          end
        end

        it 'dragging does not duplicate list' do
          selector = '[data-testid="board-list"]:not(.is-ghost) .board-header'
          expect(page).to have_selector(selector, text: development.title, count: 1)

          inspect_requests(inject_headers: { 'X-GITLAB-DISABLE-SQL-QUERY-LIMIT' => 'https://gitlab.com/gitlab-org/gitlab/-/issues/323426' }) do
            headers = all('.board-header')
            from_item = headers.at(2)
            to_item = headers.at(1)
            from_item.drag_to(to_item)
          end

          expect(page).to have_selector(selector, text: development.title, count: 1)
        end

        it 'issue moves between lists and does not show the "Development" label since the card is in the "Development" list label', quarantine: 'https://gitlab.com/gitlab-org/quality/test-failure-issues/-/issues/9301' do
          drag(list_from_index: 1, from_index: 1, list_to_index: 2)

          wait_for_board_cards(2, 7)
          wait_for_board_cards(3, 2)
          wait_for_board_cards(4, 1)

          expect(all('[data-testid="board-list"]')[2]).to have_text(issue6.title)
          expect(all('[data-testid="board-list"]')[2].all('.board-card').last).to have_no_text(development.title)
        end

        it 'issue moves between lists and does not show the "Planning" label since the card is in the "Planning" list label', quarantine: 'https://gitlab.com/gitlab-org/quality/test-failure-issues/-/issues/9301' do
          drag(list_from_index: 2, list_to_index: 1)

          wait_for_board_cards(2, 9)
          wait_for_board_cards(3, 1)
          wait_for_board_cards(4, 1)

          expect(all('[data-testid="board-list"]')[1]).to have_text(issue7.title)
          expect(all('[data-testid="board-list"]')[1].first('.board-card')).to have_no_text(planning.title)
        end

        it 'issue moves from closed', quarantine: 'https://gitlab.com/gitlab-org/quality/test-failure-issues/-/issues/9301' do
          drag(list_from_index: 2, list_to_index: 3)

          wait_for_board_cards(2, 8)
          wait_for_board_cards(3, 1)
          wait_for_board_cards(4, 2)

          expect(all('[data-testid="board-list"]')[3]).to have_text(issue8.title)
        end
      end

      context 'with filtering' do
        it 'filters by author' do
          set_filter("author", user2.username, submit: true)

          wait_for_requests
          wait_for_board_cards(2, 1)
          wait_for_empty_boards(3..4)
        end

        it 'filters by milestone' do
          set_filter("milestone", milestone.title, submit: true)

          wait_for_requests
          wait_for_board_cards(2, 1)
          wait_for_board_cards(3, 0)
          wait_for_board_cards(4, 0)
        end

        it 'filters by label with encoded character' do
          set_filter("label", a_plus.title, submit: true)

          wait_for_requests
          wait_for_board_cards(1, 1)
          wait_for_empty_boards(2..4)
        end

        it 'removes filtered labels' do
          inspect_requests(inject_headers: { 'X-GITLAB-DISABLE-SQL-QUERY-LIMIT' => 'https://gitlab.com/gitlab-org/gitlab/-/issues/323426' }) do
            set_filter("label", testing.title, submit: true)

            wait_for_board_cards(2, 1)

            find_by_testid('filtered-search-clear-button').click
            click_button 'Search'
          end

          wait_for_board_cards(2, 8)
        end

        it 'infinite scrolls list with label filter', quarantine: 'https://gitlab.com/gitlab-org/quality/test-failure-issues/-/issues/9301' do
          create_list(:labeled_issue, 20, project: project, labels: [planning, testing])

          inspect_requests(inject_headers: { 'X-GITLAB-DISABLE-SQL-QUERY-LIMIT' => 'https://gitlab.com/gitlab-org/gitlab/-/issues/323426' }) do
            set_filter("label", testing.title, submit: true)
          end

          wait_for_requests

          page.within(all('[data-testid="board-list"]')[1]) do
            expect(page.find('.board-header')).to have_text('21')
            expect(page).to have_css('.board-card', count: 10)
            expect(page).to have_text('Showing 10 of 21 issues')

            find('.board .board-list')

            inspect_requests(inject_headers: { 'X-GITLAB-DISABLE-SQL-QUERY-LIMIT' => 'https://gitlab.com/gitlab-org/gitlab/-/issues/323426' }) do
              evaluate_script("window.scrollTo(0, document.body.scrollHeight)")
              evaluate_script("document.querySelectorAll('.board .board-list')[1].scrollTop = document.querySelectorAll('.board .board-list')[1].scrollHeight")
            end

            expect(page).to have_css('.board-card', count: 20)
            expect(page).to have_text('Showing 20 of 21 issues')

            find('.board .board-list')
            inspect_requests(inject_headers: { 'X-GITLAB-DISABLE-SQL-QUERY-LIMIT' => 'https://gitlab.com/gitlab-org/gitlab/-/issues/323426' }) do
              evaluate_script("window.scrollTo(0, document.body.scrollHeight)")
              evaluate_script("document.querySelectorAll('.board .board-list')[1].scrollTop = document.querySelectorAll('.board .board-list')[1].scrollHeight")
            end

            expect(page).to have_css('.board-card', count: 21)
            expect(page).to have_text('Showing all issues')
          end
        end

        it 'filters by clicking label button on issue' do
          page.within(all('[data-testid="board-list"]')[1]) do
            expect(page).to have_css('.board-card', count: 8)
            expect(find('.board-card', match: :first)).to have_text(bug.title)
            click_link(bug.title)
            wait_for_requests
          end

          page.within('.gl-filtered-search-token') do
            expect(page).to have_text(bug.title)
          end

          wait_for_requests

          wait_for_board_cards(2, 1)
          wait_for_empty_boards(3..4)
        end
      end
    end
  end

  context 'with signed out user' do
    before do
      visit project_board_path(project, board)
      wait_for_requests
    end

    it 'displays lists without create or drag controls', :aggregate_failures do
      expect(page).to have_css('.board')
      expect(page).to have_no_button('New list')
      expect(page).to have_no_css('.gl-cursor-grab')
    end
  end

  context 'as guest user' do
    let_it_be_with_reload(:user_guest) { create(:user) }

    before_all do
      project.add_guest(user_guest)
    end

    before do
      sign_in(user_guest)
      visit project_board_path(project, board)
      wait_for_requests
    end

    it 'does not show create new list' do
      expect(page).to have_no_button('New list')
    end
  end

  def wait_for_board_cards(board_number, expected_cards)
    page.within(find("[data-testid='board-list']:nth-child(#{board_number})")) do
      expect(page.find('.board-header')).to have_text(expected_cards.to_s)
      expect(page).to have_css('.board-card', count: expected_cards)
    end
  end

  def wait_for_empty_boards(board_numbers)
    board_numbers.each do |board|
      wait_for_board_cards(board, 0)
    end
  end

  def set_filter_and_search_by_token_value(value)
    gl_filtered_search_set_input(value, submit: true)
  end

  def set_filter(type, text, submit: false)
    gl_filtered_search_set_input("#{type}:=#{text}", submit: submit)
  end

  def remove_list
    page.within(all('[data-testid="board-list"]')[1]) do
      click_button('Edit list settings')
    end

    page.within(find('.js-board-settings-sidebar')) do
      click_button 'Remove list'
    end

    page.within('.modal') do
      click_button 'Remove list'
    end
  end

  def visit_project_board(project, board)
    visit project_board_path(project, board)

    wait_for_requests
  end

  def visit_project_board_path_without_query_limit(project, board)
    inspect_requests(inject_headers: { 'X-GITLAB-DISABLE-SQL-QUERY-LIMIT' => 'https://gitlab.com/gitlab-org/gitlab/-/issues/323426' }) do
      visit_project_board(project, board)
    end
  end

  def drag(list_from_index: 0, from_index: 0, to_index: 0, list_to_index: 0)
    # ensure there is enough horizontal space for four lists
    resize_window(2000, 800)

    from_item = board_card(list_from_index, from_index)
    to_list = board_list(list_to_index)

    to_item = to_list.all('.board-card').at(to_index).presence || to_list

    from_item.drag_to(to_item)

    wait_for_requests
  end
end
