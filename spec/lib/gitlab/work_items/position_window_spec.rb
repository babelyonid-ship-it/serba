# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::WorkItems::PositionWindow, feature_category: :team_planning do
  let_it_be(:group) { create(:group) }
  let_it_be(:subgroup) { create(:group, parent: group) }
  let_it_be(:project) { create(:project, group: group) }
  let_it_be(:subgroup_project) { create(:project, group: subgroup) }
  let_it_be(:user) { create(:user, developer_of: group) }

  let_it_be(:open_items) do
    [
      create(:issue, project: project, relative_position: 100),
      create(:issue, project: subgroup_project, relative_position: 300),
      create(:issue, project: project, relative_position: 500),
      create(:issue, project: subgroup_project, relative_position: 700),
      create(:issue, project: project, relative_position: 900),
      create(:issue, project: project, relative_position: nil),
      create(:issue, project: subgroup_project, relative_position: nil)
    ]
  end

  let_it_be(:closed_items) do
    [200, 400, 600, 800].map { |position| create(:issue, :closed, project: project, relative_position: position) }
  end

  let(:relation) do
    IssuesFinder.new(user, group_id: group.id, include_subgroups: true, state: 'opened', sort: 'relative_position')
      .execute
  end

  let(:positions) { { relative_positioning_namespace_id: group.id } }
  let(:after) { nil }
  let(:limit) { 3 }

  subject(:page_ids) do
    described_class.new(relation, positions: positions, after: after, limit: limit).page_ids
  end

  shared_examples 'returns the list page' do
    it 'returns the ids the list query would return, in list order' do
      expected = Gitlab::Pagination::Keyset::Order.extract_keyset_order_object(relation)
        .apply_cursor_conditions(relation, after || {})
        .limit(limit)
        .pluck(Issue.arel_table[:id])

      expect(page_ids).to eq(expected)
    end
  end

  context 'when the first window fills the page' do
    it_behaves_like 'returns the list page'

    it 'returns the matches in position order' do
      expect(page_ids).to eq(open_items.first(3).map(&:id))
    end
  end

  context 'when the positioned items run out before the page fills' do
    let(:limit) { 6 }

    it 'returns nil so the list query serves the unpositioned items' do
      expect(page_ids).to be_nil
    end
  end

  context 'with a cursor among the unpositioned items' do
    let(:after) { { 'work_item_position_relative_position' => nil, 'id' => open_items.last(2).map(&:id).min } }

    it 'returns nil so the list query serves them' do
      expect(page_ids).to be_nil
    end
  end

  context 'when the page is smaller than the matches' do
    let(:limit) { 2 }

    it_behaves_like 'returns the list page'
  end

  context 'with a cursor' do
    let(:after) { { 'work_item_position_relative_position' => 300, 'id' => open_items[1].id } }

    it_behaves_like 'returns the list page'

    it 'starts after the cursor' do
      expect(page_ids).to eq(open_items[2..4].map(&:id))
    end
  end

  context 'when matches span several windows' do
    before do
      stub_const("#{described_class}::WINDOW_SIZE", 2)
      stub_const("#{described_class}::MAX_WINDOWS", 10)
    end

    let(:limit) { 5 }

    it_behaves_like 'returns the list page'

    it 'returns the same ids when called again' do
      window = described_class.new(relation, positions: positions, after: after, limit: limit)
      first_ids = window.page_ids

      expect(window.page_ids).to eq(first_ids)
    end

    context 'with a cursor' do
      let(:after) { { 'work_item_position_relative_position' => 300, 'id' => open_items[1].id } }
      let(:limit) { 3 }

      it_behaves_like 'returns the list page'
    end
  end

  context 'when a window holds exactly the positioned items' do
    let(:limit) { 6 }

    before do
      stub_const("#{described_class}::WINDOW_SIZE", open_items.count(&:relative_position) + closed_items.size)
    end

    it 'reads the empty window after it and returns nil' do
      expect(page_ids).to be_nil
    end
  end

  context 'when positions disagree with ids and some positions tie' do
    let_it_be(:later_items) do
      [
        create(:issue, project: subgroup_project, relative_position: 50),
        create(:issue, project: project, relative_position: 600),
        create(:issue, project: subgroup_project, relative_position: 600),
        create(:issue, :closed, project: project, relative_position: 600)
      ]
    end

    let(:limit) { 8 }

    before do
      stub_const("#{described_class}::WINDOW_SIZE", 2)
      stub_const("#{described_class}::MAX_WINDOWS", 10)
    end

    it_behaves_like 'returns the list page'

    it 'orders by position, then by id within a tie' do
      expect(page_ids.first(5)).to eq(
        [later_items[0], open_items[0], open_items[1], open_items[2], later_items[1]].map(&:id)
      )
    end

    context 'with a cursor inside a tie' do
      let(:after) { { 'work_item_position_relative_position' => 600, 'id' => later_items[1].id } }
      let(:limit) { 3 }

      it_behaves_like 'returns the list page'
    end
  end

  context 'when the first window finds no matches but later ones would' do
    let(:relation) do
      IssuesFinder.new(user, group_id: group.id, include_subgroups: true, state: 'closed', sort: 'relative_position')
        .execute
    end

    before do
      stub_const("#{described_class}::WINDOW_SIZE", 1)
    end

    it 'returns nil after reading one window' do
      relation.load
      recorder = ActiveRecord::QueryRecorder.new { expect(page_ids).to be_nil }

      expect(recorder.log.count { |sql| sql.include?('"position_window"') || sql.include?('OFFSET') }).to eq(1)
    end
  end

  context 'when walking a project by its own positions' do
    let(:positions) { { namespace_id: project.project_namespace.id } }
    let(:relation) do
      IssuesFinder.new(user, project_id: project.id, state: 'opened', sort: 'relative_position').execute
    end

    it_behaves_like 'returns the list page'

    it 'reads only the items of that project' do
      expect(page_ids).to eq([open_items[0], open_items[2], open_items[4]].map(&:id))
    end
  end

  context 'when the window budget runs out before the page fills' do
    before do
      stub_const("#{described_class}::WINDOW_SIZE", 2)
      stub_const("#{described_class}::MAX_WINDOWS", 1)
    end

    it 'returns nil so the caller runs the list query' do
      expect(page_ids).to be_nil
    end
  end

  context 'when nothing matches' do
    let(:relation) do
      IssuesFinder.new(user, group_id: group.id, include_subgroups: true, state: 'opened', sort: 'relative_position',
        iids: [non_existing_record_iid]).execute
    end

    before do
      stub_const("#{described_class}::WINDOW_SIZE", 2)
      stub_const("#{described_class}::MAX_WINDOWS", 10)
    end

    it 'returns nil after the first window' do
      relation.load
      recorder = ActiveRecord::QueryRecorder.new { expect(page_ids).to be_nil }

      expect(recorder.log.count { |sql| sql.include?('"position_window"') || sql.include?('OFFSET') }).to eq(1)
    end
  end
end
