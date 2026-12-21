# frozen_string_literal: true

require 'spec_helper'

# Records every response the board work item drawer reads for the cards on one board.
# Each scope has its own directory, and each file is named after its operation, so the
# handler serves a request by its operation name, project path, iid or id.
RSpec.describe 'Boards work item drawer Integration (GraphQL fixtures)', type: :request,
  feature_category: :planning_views do
  include ApiHelpers
  include GraphqlHelpers
  include JavaScriptFixturesHelpers

  # Fixed paths keep the drawer board's requests apart from other suites' projects.
  let_it_be(:group, freeze: false) { create(:group, :public, path: 'board-drawer-group') }
  let_it_be(:project, freeze: false) { create(:project, :public, namespace: group, path: 'board-drawer-project') }
  let_it_be(:user, freeze: false) { create(:user, name: 'Drawer Owner', username: 'drawer-owner') }
  let_it_be(:user2, freeze: false) { create(:user, name: 'Drawer Developer', username: 'drawer-developer') }

  let_it_be(:milestone, freeze: false) { create(:milestone, project: project, title: 'Drawer milestone') }
  let_it_be(:development, freeze: false) { create(:label, project: project, title: 'Development') }
  let_it_be(:stretch, freeze: false) { create(:label, project: project, title: 'Stretch') }
  let_it_be(:scoped_label_1, freeze: false) { create(:label, project: project, title: 'Scoped1::Label1') }
  let_it_be(:scoped_label_2, freeze: false) { create(:label, project: project, title: 'Scoped2::Label2') }

  let_it_be(:epic1, freeze: false) { create(:epic, group: group, title: 'Foo') }
  let_it_be(:epic2, freeze: false) { create(:epic, group: group, title: 'Bar') }

  # The relative positions order the Development list as parent, weighted, scoped.
  let_it_be(:weighted_issue, freeze: false) do
    create(:labeled_issue, project: project, title: 'Weighted issue', assignees: [user], milestone: milestone,
      labels: [development], weight: 3, relative_position: 2)
  end

  let_it_be(:parent_issue, freeze: false) do
    create(:labeled_issue, project: project, title: 'Issue with a parent', labels: [development, stretch],
      relative_position: 1)
  end

  let_it_be(:scoped_issue, freeze: false) do
    create(:labeled_issue, project: project, title: 'Scoped issue',
      labels: [development, scoped_label_1, scoped_label_2], relative_position: 3)
  end

  let_it_be(:epic_issue, freeze: false) { create(:epic_issue, issue: parent_issue, epic: epic1) }

  let_it_be_with_reload(:board) { create(:board, project: project) }
  let_it_be(:development_list, freeze: false) { create(:list, board: board, label: development, position: 0) }

  # Lists that new issues are created in. Created at the fixtures' frozen time (see
  # JavaScriptFixturesHelpers), so the iteration is the current one there too.
  let_it_be(:list_milestone, freeze: false) { create(:milestone, project: project, title: 'Milestone 1') }
  let_it_be(:iteration, freeze: false) do
    travel_to(Time.utc(2015, 7, 3, 10)) do
      create(:iteration, title: 'Iteration 1', start_date: 3.days.ago, due_date: 3.days.from_now,
        iterations_cadence: create(:iterations_cadence, title: 'Test iteration', group: group))
    end
  end

  # Saved without validation, because the licences they need are only stubbed inside examples.
  let_it_be(:milestone_list, freeze: false) do
    build(:milestone_list, board: board, project: project, milestone: list_milestone, position: 1)
      .tap { |list| list.save!(validate: false) }
  end

  let_it_be(:iteration_list, freeze: false) do
    build(:iteration_list, board: board, project: project, iteration: iteration, position: 2)
      .tap { |list| list.save!(validate: false) }
  end

  let(:licensed_features) do
    { epics: true, issue_weights: true, multiple_issue_assignees: true, scoped_labels: true, iterations: true,
      board_milestone_lists: true, board_iteration_lists: true }
  end

  base_output_path = 'graphql/boards/drawer/integration/'

  # Queries the drawer runs once per project.
  project_queries = {
    'work_item_metadata' => ['work_items/graphql/work_item_metadata.query.graphql', { ee: true }],
    'workspace_permissions' => ['work_items/graphql/workspace_permissions.query.graphql', {}],
    'namespace_work_item_types' => ['work_items/graphql/namespace_work_item_types.query.graphql', {}],
    'namespace_paths' => ['work_items/graphql/namespace_paths.query.graphql', {}],
    'project_generate_description_permissions' => ['work_items/graphql/ai_permissions_for_project.query.graphql', {}],
    'namespace_merge_requests_enabled' => ['work_items/graphql/namespace_merge_requests_enabled.query.graphql', {}],
    'work_item_description_templates_list' =>
      ['work_items/graphql/work_item_description_templates_list.query.graphql', {}],
    'work_item_types_configuration' => ['work_items/graphql/work_item_types_configuration.query.graphql', {}]
  }

  # Queries the drawer runs for each work item, by project path and iid.
  iid_queries = {
    'namespace_work_item' => 'work_items/graphql/work_item_by_iid.query.graphql',
    'work_item_notes_by_iid' => 'work_items/graphql/notes/work_item_notes_by_iid.query.graphql',
    'work_item_linked_items' => 'work_items/graphql/work_item_linked_items.query.graphql',
    'work_item_current_user_todos' => 'work_items/graphql/work_item_current_user_todos.query.graphql',
    'work_item_linked_resources' => 'work_items/graphql/work_item_linked_resources.query.graphql',
    'project_work_item_award_emojis' => 'work_items/graphql/award_emoji.query.graphql',
    'work_item_participants' => 'work_items/graphql/work_item_participants.query.graphql',
    'work_item_time_tracking' => 'work_items/graphql/work_item_time_tracking.query.graphql',
    'work_item_email_participants_by_iid' =>
      'work_items/graphql/notes/work_item_email_participants_by_iid.query.graphql'
  }

  # Queries the drawer runs for each work item, by work item id.
  id_queries = {
    'get_allowed_work_item_child_types' => 'work_items/graphql/work_item_allowed_children.query.graphql',
    'get_allowed_work_item_parent_types' => 'work_items/graphql/work_item_allowed_parent_types.query.graphql',
    'work_item_tree_query' => 'work_items/graphql/work_item_tree.query.graphql',
    'get_work_item_design_list' => 'work_items/components/design_management/graphql/design_collection.query.graphql',
    'work_item_development' => 'work_items/graphql/work_item_development.query.graphql',
    'get_work_item_notifications_by_id' => 'work_items/graphql/get_work_item_notifications_by_id.query.graphql'
  }

  cards = %i[weighted_issue parent_issue scoped_issue]

  before_all do
    project.add_maintainer(user)
    project.add_developer(user2)
    group.add_owner(user)
  end

  before do
    stub_licensed_features(licensed_features)
  end

  def expect_recorded_response(path, variables, ee: false)
    allow_unlimited_graphql_complexity

    post_graphql(get_graphql_query_as_string(path, ee: ee), current_user: user, variables: variables)

    expect_graphql_errors_to_be_empty
  end

  def board_variables
    { fullPath: project.full_path, boardId: board.to_global_id.to_s, isGroup: false, isProject: true }
  end

  def iid_variables(issue)
    { fullPath: project.full_path, iid: issue.iid.to_s, useWorkItemFeatures: true }
  end

  def work_item_gid(issue)
    WorkItem.find(issue.id).to_global_id.to_s
  end

  describe GraphQL::Query, 'board' do
    it "#{base_output_path}board/project_board.query.graphql.json" do
      expect_recorded_response('boards/graphql/project_board.query.graphql',
        { fullPath: project.full_path, boardId: board.to_global_id.to_s })
    end

    it "#{base_output_path}board/list_issues.query.graphql.json" do
      expect_recorded_response('boards/graphql/board_lists.query.graphql', board_variables, ee: true)
    end

    {
      backlog: ->(board) { board.lists.backlog.first },
      development: ->(board) { board.lists.find_by(list_type: :label) },
      milestone: ->(board) { board.lists.find_by(list_type: :milestone) },
      iteration: ->(board) { board.lists.find_by(list_type: :iteration) },
      closed: ->(board) { board.lists.closed.first }
    }.each do |name, find_list|
      it "#{base_output_path}board/lists_issues_#{name}.query.graphql.json" do
        expect_recorded_response('boards/graphql/lists_issues.query.graphql',
          board_variables.merge(id: find_list.call(board).to_global_id.to_s, first: 20))
      end
    end

    it "#{base_output_path}board/project_board_current_iteration.query.graphql.json" do
      stub_licensed_features(licensed_features.merge(scoped_issue_board: true))
      board.update!(iteration_id: Iteration::Predefined::Current.id)

      expect_recorded_response('boards/graphql/project_board.query.graphql',
        { fullPath: project.full_path, boardId: board.to_global_id.to_s })

      expect(graphql_data_at(:namespace, :board, :iteration, :id)).to eq('gid://gitlab/Iteration/-4')
    end

    it "#{base_output_path}board/board_current_iteration.query.graphql.json" do
      expect_recorded_response('boards/graphql/board_current_iteration.query.graphql',
        { fullPath: project.full_path, isGroup: false }, ee: true)

      expect(graphql_data_at(:project, :iterations, :nodes)).to be_present
    end
  end

  describe GraphQL::Query, 'project' do
    project_queries.each do |name, (path, options)|
      it "#{base_output_path}project/#{name}.query.graphql.json" do
        expect_recorded_response(path, { fullPath: project.full_path }, **options)
      end
    end

    it "#{base_output_path}project/get_project_root_ref.query.graphql.json" do
      expect_recorded_response('work_items/graphql/get_project_root_ref.query.graphql',
        { projectFullPath: project.full_path })
    end

    it "#{base_output_path}project/get_duo_workflow_status_check.query.graphql.json" do
      expect_recorded_response('ai/graphql/get_duo_workflow_status_check.query.graphql',
        { projectPath: project.full_path }, ee: true)
    end

    it "#{base_output_path}project/workspace_autocomplete_users_search.query.graphql.json" do
      expect_recorded_response('graphql_shared/queries/workspace_autocomplete_users.query.graphql',
        { fullPath: project.full_path, search: '', isProject: true })
    end

    it "#{base_output_path}project/project_labels.query.graphql.json" do
      expect_recorded_response('sidebar/components/labels/labels_select_widget/graphql/project_labels.query.graphql',
        { fullPath: project.full_path, searchTerm: '' })
    end

    it "#{base_output_path}project/project_milestones.query.graphql.json" do
      expect_recorded_response('sidebar/queries/project_milestones.query.graphql',
        { fullPath: project.full_path, title: '', state: 'active' })
    end

    it "#{base_output_path}project/current_user.query.graphql.json" do
      expect_recorded_response('graphql_shared/queries/current_user.query.graphql', {})
    end

    it "#{base_output_path}project/issue_suggestion.query.graphql.json" do
      expect_recorded_response('work_items/graphql/issues.query.graphql',
        { fullPath: project.full_path, search: 'New related work item from drawer' })

      expect(graphql_data_at(:project, :issues, :edges)).to be_empty
    end

    %w[namespace_groups_for_links_widget namespace_projects_for_links_widget].each do |name|
      it "#{base_output_path}project/#{name}.query.graphql.json" do
        expect_recorded_response("work_items/graphql/#{name}.query.graphql", { fullPath: group.full_path })
      end
    end

    it "#{base_output_path}project/group_work_items.query.graphql.json" do
      epic_type = build(:work_item_system_defined_type, :epic)

      expect_recorded_response('work_items/graphql/group_work_items.query.graphql',
        { fullPath: group.full_path, searchTerm: '', workItemTypeIds: [epic_type.to_global_id.to_s],
          includeAncestors: true, useWorkItemFeatures: true })

      expect(graphql_data_at(:namespace, :work_items, :nodes)).to be_present
    end
  end

  describe GraphQL::Query, 'work items' do
    cards.each do |card|
      iid_queries.each do |name, path|
        it "#{base_output_path}items/#{card.to_s.delete_suffix('_issue')}/#{name}.query.graphql.json" do
          expect_recorded_response(path, iid_variables(public_send(card)))
        end
      end

      it "#{base_output_path}items/#{card.to_s.delete_suffix('_issue')}/work_item_vulnerabilities.query.graphql.json" do
        expect_recorded_response('work_items/graphql/work_item_vulnerabilities.query.graphql',
          iid_variables(public_send(card)), ee: true)
      end

      id_queries.each do |name, path|
        it "#{base_output_path}items/#{card.to_s.delete_suffix('_issue')}/#{name}.query.graphql.json" do
          expect_recorded_response(path, { id: work_item_gid(public_send(card)), useWorkItemFeatures: true })
        end
      end
    end
  end

  # Each directory is one drawer edit as Rails returns it: the variables the drawer sends,
  # the mutation response, and the work item the drawer refetches after it.
  describe GraphQL::Query, 'work item updates' do
    # @param dir [String] the update's fixture directory
    # @param issue [Issue] the card the drawer edits
    # @param input [Hash] the mutation input, without the work item id
    # @param operation_name [String] the mutation the drawer sends
    # @note The work item query runs last, because the example stores its response as its own fixture.
    def record_update(dir, issue, input, operation_name)
      request = { input: { id: work_item_gid(issue), **input } }
      mutation = { 'workItemUpdate' => 'update_work_item', 'workItemUpdateParent' => 'update_parent' }

      expect_recorded_response("work_items/graphql/#{mutation[operation_name]}.mutation.graphql", request)
      expect(graphql_data_at(:work_item_update, :errors)).to be_empty
      store_frontend_fixture(response, "#{dir}#{operation_name.underscore}.mutation.graphql.json")
      store_frontend_fixture(request.to_json, "#{dir}request.json")

      expect_recorded_response('work_items/graphql/work_item_by_iid.query.graphql', iid_variables(issue))
    end

    {
      'weighted/title' => [:weighted_issue, proc {
        { title: 'Edited from the drawer', descriptionWidget: { description: weighted_issue.description.to_s } }
      }],
      'weighted/confidential' => [:weighted_issue, proc { { confidential: true } }],
      'weighted/weight_1' => [:weighted_issue, proc { { weightWidget: { weight: 1 } } }],
      'weighted/weight_removed' => [:weighted_issue, proc { { weightWidget: { weight: nil } } }],
      'weighted/add_scoped_labels' => [:weighted_issue, proc {
        { labelsWidget: { addLabelIds: [scoped_label_1, scoped_label_2].map { |l| l.to_global_id.to_s },
                          removeLabelIds: [] } }
      }],
      'weighted/add_developer' => [:weighted_issue, proc {
        { assigneesWidget: { assigneeIds: [user, user2].map { |u| u.to_global_id.to_s } } }
      }],
      'weighted/remove_assignees' => [:weighted_issue, proc { { assigneesWidget: { assigneeIds: [] } } }],
      'weighted/assign_only_developer' => [:weighted_issue, proc {
        { assigneesWidget: { assigneeIds: [user2.to_global_id.to_s] } }
      }],
      'parent/assign_developer' => [:parent_issue, proc {
        { assigneesWidget: { assigneeIds: [user2.to_global_id.to_s] } }
      }],
      'parent/assign_current_user' => [:parent_issue, proc {
        { assigneesWidget: { assigneeIds: [user.to_global_id.to_s] } }
      }],
      'parent/change_parent' => [:parent_issue, proc {
        { hierarchyWidget: { parentId: WorkItem.find(epic2.issue_id).to_global_id.to_s } }
      }, 'workItemUpdateParent'],
      'scoped/remove_scoped_label' => [:scoped_issue, proc {
        { labelsWidget: { addLabelIds: [], removeLabelIds: [scoped_label_1.to_global_id.to_s] } }
      }]
    }.each do |name, (card, input, operation_name)|
      dir = "#{base_output_path}items/#{name.sub('/', '/updates/')}/"

      it "#{dir}namespace_work_item.query.graphql.json" do
        record_update(dir, public_send(card), instance_exec(&input), operation_name || 'workItemUpdate')

        expect(graphql_data_at(:namespace, :work_item)).to be_present
      end
    end
  end

  # The board opens each issue it creates in the drawer, so the drawer's queries are recorded in
  # the same example as the create mutation, while the ids they request exist.
  describe GraphQL::Query, 'new issues' do
    def record_fixture(file, path, variables, ee: false)
      expect_recorded_response(path, variables, ee: ee)
      store_frontend_fixture(response, file)
    end

    # @note The work item query runs last, because the example stores its response as its own fixture.
    def record_new_issue(dir, input, queries)
      request = { input: { title: 'new issue', labelIds: [], assigneeIds: [], projectPath: project.full_path,
                           weight: nil, iterationCadenceId: nil, **input } }
      record_fixture("#{dir}create_issue.mutation.graphql.json", 'boards/graphql/issue_create.mutation.graphql',
        request)
      expect(graphql_data_at(:create_issuable, :errors)).to be_empty
      store_frontend_fixture(request.to_json, "#{dir}request.json")

      issue = Issue.find(GlobalID.parse(graphql_data_at(:create_issuable, :issuable, :id)).model_id)
      record_fixture("#{dir}work_item_vulnerabilities.query.graphql.json",
        'work_items/graphql/work_item_vulnerabilities.query.graphql', iid_variables(issue), ee: true)
      queries[:id].each do |name, path|
        record_fixture("#{dir}#{name}.query.graphql.json", path,
          { id: work_item_gid(issue), useWorkItemFeatures: true })
      end
      queries[:iid].reverse_each do |name, path|
        record_fixture("#{dir}#{name}.query.graphql.json", path, iid_variables(issue))
      end

      issue
    end

    it "#{base_output_path}items/new_current_iteration/namespace_work_item.query.graphql.json" do
      queries = { iid: iid_queries, id: id_queries }
      backlog_issue = record_new_issue("#{base_output_path}items/new_backlog/", {}, queries)

      update_dir = "#{base_output_path}items/new_backlog/updates/weight_10/"
      request = { input: { id: work_item_gid(backlog_issue), weightWidget: { weight: 10 } } }
      record_fixture("#{update_dir}work_item_update.mutation.graphql.json",
        'work_items/graphql/update_work_item.mutation.graphql', request)
      store_frontend_fixture(request.to_json, "#{update_dir}request.json")
      record_fixture("#{update_dir}namespace_work_item.query.graphql.json",
        'work_items/graphql/work_item_by_iid.query.graphql', iid_variables(backlog_issue))

      record_new_issue("#{base_output_path}items/new_milestone/", { milestoneId: list_milestone.to_global_id.to_s },
        queries)
      record_new_issue("#{base_output_path}items/new_iteration/", { iterationId: iteration.to_global_id.to_s }, queries)
      current_iteration_issue = record_new_issue("#{base_output_path}items/new_current_iteration/",
        { iterationWildcardId: 'CURRENT', iterationCadenceId: iteration.iterations_cadence.to_global_id.to_s }, queries)

      expect(current_iteration_issue.iteration).to eq(iteration)
    end
  end

  describe GraphQL::Query, 'variants' do
    # The weight and multiple-assignee licences only change what the backend returns, so
    # these record the unlicensed payloads for the frontend to render.
    {
      'weight' => :issue_weights,
      'single_assignee' => :multiple_issue_assignees
    }.each do |name, licence|
      it "#{base_output_path}variants/namespace_work_item_#{name}_unlicensed.query.graphql.json" do
        stub_licensed_features(licensed_features.merge(licence => false))

        expect_recorded_response('work_items/graphql/work_item_by_iid.query.graphql', iid_variables(weighted_issue))
      end
    end

    {
      'spent' => ->(issue, user) { issue.timelogs.create!(time_spent: 3600, user: user) },
      'estimate' => ->(issue, _user) { issue.update!(time_estimate: 3600) },
      'estimate_and_spent' => ->(issue, user) do
        issue.timelogs.create!(time_spent: 1800, user: user)
        # The timelog touches the issue, so the estimate goes on a fresh copy to be saved.
        Issue.find(issue.id).update!(time_estimate: 3600)
      end
    }.each do |name, seed|
      it "#{base_output_path}variants/work_item_time_tracking_#{name}.query.graphql.json" do
        seed.call(weighted_issue, user)

        expect_recorded_response('work_items/graphql/work_item_time_tracking.query.graphql',
          iid_variables(weighted_issue))
      end
    end
  end
end
