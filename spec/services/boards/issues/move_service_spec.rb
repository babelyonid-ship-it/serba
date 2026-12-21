# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Boards::Issues::MoveService, feature_category: :planning_views do
  describe '#execute' do
    context 'when parent is a project' do
      let_it_be(:project) { create(:project) }
      let_it_be(:user) { create(:user, developer_of: project) }
      let_it_be(:board1) { create(:board, project: project) }
      let_it_be(:board2) { create(:board, project: project) }

      let_it_be(:bug) { create(:label, project: project, name: 'Bug') }
      let_it_be(:development) { create(:label, project: project, name: 'Development') }
      let_it_be(:testing) { create(:label, project: project, name: 'Testing') }
      let_it_be(:regression) { create(:label, project: project, name: 'Regression') }

      let_it_be(:list1)  { create(:list, board: board1, label: development, position: 0) }
      let_it_be(:list2)  { create(:list, board: board1, label: testing, position: 1) }
      let_it_be(:closed) { create(:closed_list, board: board1) }

      let_it_be(:parent) { project }

      it_behaves_like 'issues move service'
    end

    context 'when parent is a group' do
      let_it_be(:group) { create(:group) }
      let_it_be(:user) { create(:user, developer_of: group) }
      let_it_be(:project) { create(:project, namespace: group) }
      let_it_be(:board1) { create(:board, group: group) }
      let_it_be(:board2) { create(:board, group: group) }

      let_it_be(:bug) { create(:group_label, group: group, name: 'Bug') }
      let_it_be(:development) { create(:group_label, group: group, name: 'Development') }
      let_it_be(:testing) { create(:group_label, group: group, name: 'Testing') }
      let_it_be(:regression) { create(:group_label, group: group, name: 'Regression') }

      let_it_be(:list1)  { create(:list, board: board1, label: development, position: 0) }
      let_it_be(:list2)  { create(:list, board: board1, label: testing, position: 1) }
      let_it_be(:closed) { create(:closed_list, board: board1) }

      let_it_be(:parent) { group }

      it_behaves_like 'issues move service', true
    end
  end
end
