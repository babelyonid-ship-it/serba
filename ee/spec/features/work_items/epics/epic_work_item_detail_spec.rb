# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Epic work item detail', :js, feature_category: :team_planning do
  let_it_be_with_refind(:user) { create(:user) }

  let_it_be(:group) { create(:group, :nested, developers: user) }
  let_it_be_with_reload(:work_item) do
    create(:work_item, :epic_with_legacy_epic, :group_level, namespace: group)
  end

  let(:work_items_path) { group_epic_path(group, work_item.iid) }

  context 'for signed in user' do
    before do
      stub_licensed_features(epic_colors: true, epics: true, linked_items_epics: true,
        related_epics: true, subepics: true)
      page.current_window.resize_to(1200, 2400)
      sign_in(user)
      visit work_items_path

      # The child items card mounts after the linked items card and pushes it down by one card,
      # which is the exact gap between their "Add" buttons, so a click aimed at the linked items
      # card before the shift reaches the child items card instead.
      find_by_testid('work-item-tree')
      find_by_testid('work-item-relationships')
    end

    # Title, todos, confidentiality and notifications run in epic_boards_sidebar_spec.rb, closing and health status in
    # okr_spec.rb, group assignees and the other widgets in ee/spec/frontend/integration/work_items/.
    # Rolled up dates stay here: the backend computes them and syncs them to the legacy epic.
    it_behaves_like 'work items rolled up dates'

    # jsdom has no layout, so drag-and-drop reorder cannot move to the integration suite.
    context 'with child epics' do
      before_all do
        ['Child 1', 'Child 2', 'Child 3'].each_with_index do |title, index|
          child = create(:work_item, :epic_with_legacy_epic, namespace: group, title: title)
          link = create(:parent_link, work_item_parent: work_item, work_item: child, relative_position: index * 100)
          child.synced_epic.update!(parent: work_item.synced_epic, work_item_parent_link: link)
        end
      end

      it 'reorders child items by drag and drop', :aggregate_failures do
        within_testid('work-item-tree') do
          expect(page).to have_css('.tree-item', count: 3)

          # The optimistic response reuses the titles on the page, so only the server's reply shows the new one.
          WorkItem.find_by!(namespace: group, title: 'Child 1').update!(title: 'Child 1 (saved)')

          find('.tree-item:nth-child(1)').drag_to(find('.tree-item:nth-child(3)'))

          expect(page).to have_css('.tree-item:nth-child(1) .item-title', text: 'Child 2')
          expect(page).to have_css('.tree-item:nth-child(2) .item-title', text: 'Child 3')
          expect(page).to have_css('.tree-item:nth-child(3) .item-title', text: 'Child 1 (saved)')
        end
      end
    end
  end

  context 'without epics license' do
    before do
      stub_licensed_features(epics: false)
      sign_in(user)
      visit work_items_path
    end

    it 'shows 404' do
      expect(page).to have_text 'Page not found'
    end
  end
end
