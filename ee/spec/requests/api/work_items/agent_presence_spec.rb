# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'API::WorkItems agent_presence feature', feature_category: :duo_agent_platform do
  let_it_be(:group) { create(:group, :private) }
  let_it_be(:project) { create(:project, :private, group: group) }
  let_it_be(:user) { create(:user, developer_of: project) }
  let_it_be(:other_member) { create(:user, developer_of: project) }
  let_it_be(:catalog_item) { create(:ai_catalog_item, :agent, project: project, name: 'Developer Agent') }
  let_it_be(:workflow) do
    create(:duo_workflows_workflow, project: project, user: user,
      ai_catalog_item_version: catalog_item.latest_version,
      source_type: :slack, source_link: 'https://slack.com/archives/C123/p456')
  end

  let_it_be(:work_item) { create(:work_item, :issue, project: project) }
  let_it_be(:plain_work_item) { create(:work_item, :issue, project: project) }

  # read_duo_workflow needs :duo_workflow on the container, which reads the viewer's Duo seat.
  let_it_be(:add_on_purchase) { create(:gitlab_subscription_add_on_purchase, :duo_enterprise, :self_managed) }

  let(:list_path) { "/projects/#{project.id}/-/work_items" }
  let(:show_path) { "#{list_path}/#{work_item.iid}" }
  let(:params) { { features: 'agent_presence' } }
  let(:current_user) { user }

  before_all do
    create(:gitlab_subscription_user_add_on_assignment, user: user, add_on_purchase: add_on_purchase)
    create(:duo_workflows_workflow_work_item, workflow: workflow, work_item: work_item, project: project,
      link_type: :created)
  end

  before do
    stub_licensed_features(ai_features: true)
    allow(::Gitlab::Llm::StageCheck).to receive(:available?).and_return(true)
  end

  def presence_for(item)
    json_response.find { |json| json['id'] == item.id }.dig('features', 'agent_presence')
  end

  # @note Both endpoints run queries of their own for each project they list, so the count is taken with and
  #   without the feature and the difference, the cost of the presence, is what must not grow.
  def presence_query_count(path)
    with_presence = ActiveRecord::QueryRecorder.new(skip_cached: false) do
      get api(path, current_user), params: params
    end
    without_presence = ActiveRecord::QueryRecorder.new(skip_cached: false) do
      get api(path, current_user)
    end

    with_presence.count - without_presence.count
  end

  describe 'GET /projects/:id/-/work_items' do
    it 'exposes the presence of the session that created the work item', :aggregate_failures do
      get api(list_path, current_user), params: params

      expect(response).to have_gitlab_http_status(:ok)
      expect(presence_for(work_item)).to match(
        'session_id' => workflow.to_gid.to_s,
        'session_web_path' => "/#{project.full_path}/-/automate/agent-sessions/#{workflow.id}",
        'agent_name' => 'Developer Agent',
        'agent_catalog_web_path' => "/explore/ai-catalog/agents/#{catalog_item.id}",
        'source_type' => 'slack',
        'source_link' => 'https://slack.com/archives/C123/p456',
        'trigger_source' => 'human',
        'user' => a_hash_including('id' => user.id, 'username' => user.username),
        'user_permissions' => { 'read_duo_workflow' => true }
      )
    end

    it 'exposes null for a work item no session created' do
      get api(list_path, current_user), params: params

      expect(presence_for(plain_work_item)).to be_nil
    end

    it 'exposes an empty list when no work item matches' do
      get api(list_path, current_user), params: params.merge(state: 'closed')

      expect(response).to have_gitlab_http_status(:ok)
      expect(json_response).to be_empty
    end

    it 'does not expose the feature unless requested' do
      get api(list_path, current_user)

      expect(json_response.first['features']).to be_nil
    end

    context 'when the viewer cannot read the session' do
      let(:current_user) { other_member }

      it 'exposes the presence without the session path or source link', :aggregate_failures do
        get api(list_path, current_user), params: params

        expect(presence_for(work_item)).to include(
          'session_id' => workflow.to_gid.to_s,
          'agent_name' => 'Developer Agent',
          'session_web_path' => nil,
          'source_link' => nil,
          'user_permissions' => { 'read_duo_workflow' => false }
        )
      end
    end

    context 'when listing more work items' do
      let(:group_list_path) { "/groups/#{group.id}/-/work_items?include_descendants=true" }

      # @note Each session has its own project, user and catalog item, so a query per project, user or catalog
      #   item would show up in the count.
      def create_session_work_item
        subgroup_project = create(:project, :private, group: create(:group, :private, parent: group))
        author = create(:user, developer_of: subgroup_project)
        catalog_item = create(:ai_catalog_item, :agent, project: subgroup_project, name: 'Developer Agent')
        session = create(:duo_workflows_workflow, project: subgroup_project, user: author,
          ai_catalog_item_version: catalog_item.latest_version)
        item = create(:work_item, :issue, project: subgroup_project)
        create(:duo_workflows_workflow_work_item, workflow: session, work_item: item, project: subgroup_project,
          link_type: :created)
        subgroup_project.add_developer(user)
        item
      end

      it 'does not issue more queries per work item', :aggregate_failures do
        create_session_work_item

        # Settle one-time lazy writes before the baseline so they don't skew the count.
        presence_query_count(group_list_path)
        baseline = presence_query_count(group_list_path)

        extra_items = Array.new(3) { create_session_work_item }

        presence_query_count(group_list_path)

        expect(presence_query_count(group_list_path)).to eq(baseline)

        get api(group_list_path, current_user), params: params

        expect(response).to have_gitlab_http_status(:ok)
        expect(presence_for(extra_items.last)).to include('agent_name' => 'Developer Agent')
      end
    end

    context 'when a page mixes root groups' do
      let_it_be(:other_root_group) { create(:group, :private) }
      let(:linked_items_path) { "#{show_path}/linked_items" }

      # @note The page already holds one item from each root group before the baseline, so the per-root
      #   cost of authorizing is in the count and only a cost per added item can fail it.
      def link_session_work_item(root_group)
        linked_project = create(:project, :private, group: create(:group, :private, parent: root_group))
        linked_project.add_developer(user)
        author = create(:user, developer_of: linked_project)
        catalog_item = create(:ai_catalog_item, :agent, project: linked_project, name: 'Developer Agent')
        session = create(:duo_workflows_workflow, project: linked_project, user: author,
          ai_catalog_item_version: catalog_item.latest_version)
        item = create(:work_item, :issue, project: linked_project)
        create(:duo_workflows_workflow_work_item, workflow: session, work_item: item, project: linked_project,
          link_type: :created)
        create(:work_item_link, source: work_item, target: item)
        item
      end

      it 'does not issue more queries per work item', :aggregate_failures do
        link_session_work_item(group)
        link_session_work_item(other_root_group)

        # Settle one-time lazy writes before the baseline so they don't skew the count.
        presence_query_count(linked_items_path)
        baseline = presence_query_count(linked_items_path)

        items = Array.new(2) { link_session_work_item(group) }
        other_root_items = Array.new(2) { link_session_work_item(other_root_group) }

        presence_query_count(linked_items_path)

        expect(presence_query_count(linked_items_path)).to eq(baseline)

        get api(linked_items_path, current_user), params: params

        expect(response).to have_gitlab_http_status(:ok)
        expect(presence_for(items.last)).to include('agent_name' => 'Developer Agent')
        expect(presence_for(other_root_items.last)).to include('agent_name' => 'Developer Agent')
      end
    end
  end

  describe 'GET /projects/:id/-/work_items/:work_item_iid' do
    it 'exposes the presence', :aggregate_failures do
      get api(show_path, current_user), params: params

      expect(response).to have_gitlab_http_status(:ok)
      expect(json_response.dig('features', 'agent_presence')).to include(
        'session_id' => workflow.to_gid.to_s,
        'user_permissions' => { 'read_duo_workflow' => true }
      )
    end
  end
end
