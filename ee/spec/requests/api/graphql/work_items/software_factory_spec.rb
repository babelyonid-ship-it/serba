# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Software Factory state of a work item', feature_category: :dap_triggers do
  include GraphqlHelpers

  let_it_be(:group) { create(:group) }
  let_it_be(:project) do
    create(:project, :custom_repo, group: group,
      files: { Gitlab::Ai::DapFactory::Configuration::PATH => { 'status' => { 'triage' => 'In progress' } }.to_yaml })
  end

  let_it_be(:developer) { create(:user, developer_of: project) }
  let_it_be(:work_item) { create(:work_item, :issue, project: project) }
  let_it_be(:other_work_item) { create(:work_item, :issue, project: project) }

  let(:current_user) { developer }
  let(:software_factory) { graphql_data_at(:work_item, :widgets, 0) }
  let(:fields) do
    <<~FIELDS
      widgets(onlyTypes: [AGENT_PLAN]) {
        ... on WorkItemWidgetAgentPlan {
          softwareFactory { canSend inFactory }
        }
      }
    FIELDS
  end

  let(:query) { graphql_query_for(:work_item, { id: work_item.to_global_id.to_s }, fields) }

  def create_automation(project)
    create(:ai_flow_trigger, project: project, event_types: [Ai::FlowTrigger::EVENT_TYPES[:work_item]],
      filter: {
        'work_item' => {
          'rules' => [
            { 'field' => 'status.name', 'operator' => 'in', 'value' => ['In progress'] },
            { 'field' => 'software_factory_enabled', 'operator' => 'in', 'value' => [true] }
          ]
        }
      })
  end

  before_all do
    create_automation(project)
  end

  before do
    stub_licensed_features(ai_workflows: true, work_item_status: true)
    stub_ee_application_setting(duo_features_enabled: true)
    allow(Gitlab::Llm::StageCheck).to receive(:available?).and_return(true)
    # Each user can use the GitLab Duo Agent Platform, so the role decides who can start automations.
    allow_next_instance_of(::Ai::UserAuthorizer) do |authorizer|
      allow(authorizer).to receive(:allowed_to_use?).and_return(true)
    end
  end

  it 'returns the state for a user who can send the work item' do
    post_graphql(query, current_user: current_user)

    expect_graphql_errors_to_be_empty
    expect(software_factory).to eq('softwareFactory' => { 'canSend' => true, 'inFactory' => false })
  end

  context 'when the user can set the status but cannot start automations' do
    let(:current_user) { create(:user, reporter_of: project) }

    it 'returns canSend false' do
      post_graphql(query, current_user: current_user)

      expect_graphql_errors_to_be_empty
      expect(software_factory).to eq('softwareFactory' => { 'canSend' => false, 'inFactory' => false })
    end
  end

  context 'when the work item is in the factory' do
    let_it_be(:work_item) { create(:work_item, :issue, project: project) }

    before_all do
      WorkItems::AgentPlan.enable_ai_planning_for(work_item)
      status_id = WorkItems::Statuses::SystemDefined::Status.find_by_name('In progress').id
      create(:work_item_current_status, work_item_id: work_item.id, system_defined_status_id: status_id)
    end

    it 'returns inFactory true and canSend false' do
      post_graphql(query, current_user: current_user)

      expect(software_factory).to eq('softwareFactory' => { 'canSend' => false, 'inFactory' => true })
    end
  end

  context 'when asking for the stages' do
    let(:fields) do
      <<~FIELDS
        widgets(onlyTypes: [AGENT_PLAN]) {
          ... on WorkItemWidgetAgentPlan {
            softwareFactory { inFactory stages }
          }
        }
      FIELDS
    end

    it 'returns no stages for a work item that is not in the factory' do
      post_graphql(query, current_user: current_user)

      expect_graphql_errors_to_be_empty
      expect(software_factory).to eq('softwareFactory' => { 'inFactory' => false, 'stages' => [] })
    end

    context 'when the work item is in the factory' do
      let_it_be(:work_item) { create(:work_item, :issue, project: project) }

      before_all do
        WorkItems::AgentPlan.enable_ai_planning_for(work_item)
        status_id = WorkItems::Statuses::SystemDefined::Status.find_by_name('In progress').id
        create(:work_item_current_status, work_item_id: work_item.id, system_defined_status_id: status_id)
      end

      it 'returns the stage of its status' do
        post_graphql(query, current_user: current_user)

        expect_graphql_errors_to_be_empty
        expect(software_factory).to eq('softwareFactory' => { 'inFactory' => true, 'stages' => ['triage'] })
      end

      context 'when the user cannot read the software factory of the project' do
        let(:current_user) { create(:user, reporter_of: project) }

        it 'returns no stages' do
          post_graphql(query, current_user: current_user)

          expect_graphql_errors_to_be_empty
          expect(software_factory).to eq('softwareFactory' => { 'inFactory' => true, 'stages' => [] })
        end
      end

      context 'with a granular token that can read the work item, the code and the software factory' do
        let(:pat) do
          create(:granular_pat, user: developer, boundary: ::Authz::Boundary.for(project),
            permissions: %w[read_work_item read_code read_ai_catalog_software_factory])
        end

        it 'returns the stage of the work item', :aggregate_failures do
          post_graphql(query, token: { personal_access_token: pat })

          expect(graphql_errors).to be_nil
          expect(software_factory).to eq('softwareFactory' => { 'inFactory' => true, 'stages' => ['triage'] })
        end
      end

      context 'with a granular token that can only read the work item' do
        let(:pat) do
          create(:granular_pat, user: developer, boundary: ::Authz::Boundary.for(project),
            permissions: %w[read_work_item])
        end

        it 'returns the work item with no stages', :aggregate_failures do
          post_graphql(query, token: { personal_access_token: pat })

          expect(graphql_errors).to be_nil
          expect(software_factory).to eq('softwareFactory' => { 'inFactory' => true, 'stages' => [] })
        end
      end
    end
  end

  context 'when .gitlab-dap-factory.yml has no triage status' do
    let_it_be(:project_without_triage) do
      create(:project, :custom_repo, group: group, developers: developer,
        files: { Gitlab::Ai::DapFactory::Configuration::PATH => { 'status' => { 'build' => 'In progress' } }.to_yaml })
    end

    let_it_be(:work_item) { create(:work_item, :issue, project: project_without_triage) }

    before_all do
      create_automation(project_without_triage)
    end

    it 'returns canSend false' do
      post_graphql(query, current_user: current_user)

      expect(software_factory).to eq('softwareFactory' => { 'canSend' => false, 'inFactory' => false })
    end
  end

  context 'when the dap_software_factory feature flag is disabled' do
    before do
      stub_feature_flags(dap_software_factory: false)
    end

    it 'returns null' do
      post_graphql(query, current_user: current_user)

      expect_graphql_errors_to_be_empty
      expect(software_factory).to eq('softwareFactory' => nil)
    end
  end

  context 'when the query asks for more than one work item' do
    let(:query) do
      graphql_query_for(:project, { full_path: project.full_path },
        query_graphql_field(:work_items, { iids: [work_item.iid.to_s, other_work_item.iid.to_s] },
          "nodes { #{fields} }"))
    end

    it 'returns an error' do
      post_graphql(query, current_user: current_user)

      expect_graphql_errors_to_include('"softwareFactory" field can be requested only for 1 WorkItemWidgetAgentPlan')
    end
  end

  it_behaves_like 'authorizing granular token permissions for GraphQL with a skipped child type', :read_work_item do
    let(:user) { developer }
    let(:boundary_object) { project }
    let(:request) { post_graphql(query, token: { personal_access_token: pat }) }
    let(:skipped_data_path) { [:work_item, :widgets, 0, :software_factory] }
  end
end
