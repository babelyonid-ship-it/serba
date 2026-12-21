# frozen_string_literal: true

RSpec.shared_context 'labels from nested groups and projects' do
  let_it_be(:group, freeze: false) { create(:group) }
  let_it_be(:group_label, freeze: false) { create(:group_label, group: group, name: 'Group label') }
  let_it_be(:project, freeze: false) { create(:project, group: group) }
  let_it_be(:project_label, freeze: false) { create(:label, project: project, name: 'Project label') }

  let_it_be(:subgroup, freeze: false) { create(:group, parent: group) }
  let_it_be(:subgroup_label, freeze: false) { create(:group_label, group: subgroup, name: 'Subgroup label') }
  let_it_be(:subproject, freeze: false) { create(:project, group: subgroup) }
  let_it_be(:subproject_label, freeze: false) { create(:label, project: subproject, name: 'Subproject label') }

  let_it_be(:subgroup2, freeze: false) { create(:group, parent: group) }
  let_it_be(:subgroup2_label, freeze: false) { create(:group_label, group: subgroup2, name: 'Subgroup2 label') }

  let_it_be(:maintainer, freeze: false) { create(:user) }

  let(:labels_select) { find("[data-testid='sidebar-labels']") }
  let(:labels_dropdown) { labels_select.find('[data-testid="dropdown-content"]') }

  let(:work_item_labels_select) { find_by_testid('work-item-labels') }
  let(:work_item_labels_dropdown) { work_item_labels_select.find('[data-testid="base-dropdown-menu"]') }

  before_all do
    group.add_maintainer(maintainer)
  end

  before do
    sign_in(maintainer)
  end
end

RSpec.shared_examples "work item from a direct descendant project is selected" do
  context 'when editing labels' do
    before do
      click_card(card)

      within(work_item_labels_select) do
        click_button 'Edit'

        wait_for_requests
      end
    end

    it "displays labels from the top-level group and the project, but not from the project's siblings or their " \
      'descendants', :aggregate_failures do
      expect(work_item_labels_dropdown).to have_content(group_label.name)
      expect(work_item_labels_dropdown).to have_content(project_label.name)
      expect(work_item_labels_dropdown).to have_no_content(subgroup_label.name)
      expect(work_item_labels_dropdown).to have_no_content(subproject_label.name)
    end
  end
end

RSpec.shared_examples "work item from a subgroup's project is selected" do
  context 'when editing labels' do
    before do
      click_card(card)

      within(work_item_labels_select) do
        click_button 'Edit'

        wait_for_requests
      end
    end

    it "displays labels from the top-level group, the subgroup, and the project, but not from the subgroup's " \
      'siblings (project or group)', :aggregate_failures do
      expect(work_item_labels_dropdown).to have_content(group_label.name)
      expect(work_item_labels_dropdown).to have_content(subgroup_label.name)
      expect(work_item_labels_dropdown).to have_content(subproject_label.name)
      expect(work_item_labels_dropdown).to have_no_content(project_label.name)
      expect(work_item_labels_dropdown).to have_no_content(subgroup2_label.name)
    end
  end
end
