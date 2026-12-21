# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ai::DapFactory::FlowResolver, :aggregate_failures, feature_category: :dap_triggers do
  let_it_be(:gitlab_org) { create(:group, path: 'gitlab-org') }
  let_it_be(:gitlab_project) { create(:project, group: gitlab_org, path: 'gitlab') }
  let_it_be(:other_project) { create(:project, group: create(:group)) }
  let_it_be_with_reload(:project) { create(:project, group: create(:group)) }
  let_it_be(:organization) { project.organization }

  let_it_be(:developer_flow) do
    create(:ai_catalog_item, :flow, :public, organization: organization, foundational_flow_reference: 'developer/v1')
  end

  let_it_be(:triage_flow) do
    create(:ai_catalog_item, :flow, :public, organization: organization, project: gitlab_project,
      name: 'Software Factory Triage')
  end

  let_it_be(:custom_flow) { create(:ai_catalog_item, :flow, :public, organization: organization) }

  let_it_be(:consumers) do
    [developer_flow, triage_flow, custom_flow].index_with do |item|
      create(:ai_catalog_item_consumer, :child_item_consumer, project: project, item: item)
    end
  end

  let(:developer) { definition_flow('developer', foundational: 'developer/v1') }
  let(:triage) do
    definition_flow('triage', foundational: 'triage/v1', catalog_projects: %w[gitlab-org/gitlab],
      catalog_name: 'Software Factory Triage')
  end

  subject(:resolver) { described_class.new(project) }

  before do
    allow(Gitlab::Llm::StageCheck).to receive(:available?).and_return(true)
  end

  def definition_flow(key, foundational: nil, catalog_projects: nil, catalog_name: nil)
    Gitlab::Ai::DapFactory::Definition::Flow.new(key: key, foundational: foundational,
      catalog_projects: catalog_projects, catalog_name: catalog_name)
  end

  it 'uses the foundational flow of a definition flow that the instance registers' do
    expect(resolver.consumer_ids([developer])).to eq(developer => consumers[developer_flow].id)
  end

  it 'uses the AI Catalog flow of that name and project while the foundational flow is not registered' do
    expect(resolver.consumer_ids([triage])).to eq(triage => consumers[triage_flow].id)
  end

  it 'prefers the foundational flow once the instance registers it' do
    registered_triage = create(:ai_catalog_item, :flow, :public, organization: organization,
      foundational_flow_reference: 'triage/v1')
    registered_consumer = create(:ai_catalog_item_consumer, :child_item_consumer, project: project,
      item: registered_triage)
    allow(Ai::Catalog::FoundationalFlow).to receive(:find_by_reference).and_call_original
    allow(Ai::Catalog::FoundationalFlow).to receive(:find_by_reference).with('triage/v1')
      .and_return(instance_double(Ai::Catalog::FoundationalFlow))

    expect(resolver.consumer_ids([triage])).to eq(triage => registered_consumer.id)
  end

  it 'does not use a flow of that name published by another project' do
    impostor = create(:ai_catalog_item, :flow, :public, organization: organization, project: other_project,
      name: 'Software Factory Relay')
    create(:ai_catalog_item_consumer, :child_item_consumer, project: project, item: impostor)
    relay = definition_flow('relay', foundational: 'relay/v1', catalog_projects: %w[gitlab-org/gitlab],
      catalog_name: 'Software Factory Relay')

    expect(resolver.consumer_ids([relay])).to be_empty
  end

  it 'finds nothing for a foundational flow the instance does not register, with no AI Catalog flow to fall back on' do
    expect(resolver.consumer_ids([definition_flow('goal', foundational: 'goal/v1')])).to be_empty
  end

  it 'refuses something that is not a flow' do
    expect { resolver.consumer_ids([:developer]) }.to raise_error(ArgumentError, ':developer is not a flow')
  end

  it 'finds nothing when no catalog project exists on the instance' do
    flow = definition_flow('triage', catalog_projects: %w[missing/project missing/other],
      catalog_name: 'Software Factory Triage')

    expect(resolver.consumer_ids([flow])).to be_empty
  end

  context 'when the definition flow lists several catalog projects' do
    let_it_be(:gitlab_com_project) { create(:project, group: create(:group, path: 'gitlab-com'), path: 'gitlab') }

    let_it_be(:gitlab_com_relay) do
      create(:ai_catalog_item, :flow, :public, organization: organization, project: gitlab_com_project,
        name: 'Software Factory Relay')
    end

    let_it_be(:gitlab_com_consumer) do
      create(:ai_catalog_item_consumer, :child_item_consumer, project: project, item: gitlab_com_relay)
    end

    it 'uses the flow of whichever project the project enabled' do
      create(:ai_catalog_item, :flow, :public, organization: organization, project: gitlab_project,
        name: 'Software Factory Relay')
      relay = definition_flow('relay', catalog_projects: %w[gitlab-org/gitlab gitlab-com/gitlab],
        catalog_name: 'Software Factory Relay')

      expect(resolver.consumer_ids([relay])).to eq(relay => gitlab_com_consumer.id)
    end

    it 'uses the older consumer when the project enabled the flow of both projects' do
      gitlab_org_relay = create(:ai_catalog_item, :flow, :public, organization: organization,
        project: gitlab_project, name: 'Software Factory Relay')
      create(:ai_catalog_item_consumer, :child_item_consumer, project: project, item: gitlab_org_relay)
      relay = definition_flow('relay', catalog_projects: %w[gitlab-org/gitlab gitlab-com/gitlab],
        catalog_name: 'Software Factory Relay')

      expect(resolver.consumer_ids([relay])).to eq(relay => gitlab_com_consumer.id)
    end

    it 'skips a listed project that does not exist' do
      relay = definition_flow('relay', catalog_projects: %w[missing/project gitlab-com/gitlab],
        catalog_name: 'Software Factory Relay')

      expect(resolver.consumer_ids([relay])).to eq(relay => gitlab_com_consumer.id)
    end
  end

  it 'resolves the project choice of an AI Catalog item ID or a foundational flow reference' do
    expect(resolver.consumer_ids([custom_flow.id, 'developer/v1']))
      .to eq(custom_flow.id => consumers[custom_flow].id, 'developer/v1' => consumers[developer_flow].id)
  end

  it 'leaves out a flow with no enabled consumer in the project' do
    disabled_flow = create(:ai_catalog_item, :flow, :public, organization: organization)
    create(:ai_catalog_item_consumer, :child_item_consumer, project: project, item: disabled_flow, enabled: false)
    elsewhere_flow = create(:ai_catalog_item, :flow, :public, organization: organization)
    create(:ai_catalog_item_consumer, :child_item_consumer, project: other_project, item: elsewhere_flow)

    expect(resolver.consumer_ids([disabled_flow.id, elsewhere_flow.id, developer])).to eq(
      developer => consumers[developer_flow].id
    )
  end

  it 'leaves out a flow that the settings of the top-level group block' do
    project.root_ancestor.namespace_settings.update!(duo_custom_flows_enabled: false)

    expect(resolver.consumer_ids([custom_flow.id, triage, developer])).to eq(developer => consumers[developer_flow].id)
  end

  it 'leaves out an external agent when the project does not have the third-party flows add-on' do
    external_agent = create(:ai_catalog_item, :third_party_flow, :public, organization: organization)
    create(:ai_catalog_item_consumer, :child_item_consumer, project: project, item: external_agent)
    allow(Gitlab::Llm::StageCheck).to receive(:available?)
      .with(anything, :ai_catalog_third_party_flows).and_return(false)

    expect(resolver.consumer_ids([external_agent.id])).to be_empty
  end

  it 'leaves out a beta foundational flow until beta features are turned on' do
    beta_flow = create(:ai_catalog_item, :flow, :public, organization: organization,
      foundational_flow_reference: 'workplan/v1')
    consumer = create(:ai_catalog_item_consumer, :child_item_consumer, project: project, item: beta_flow)
    allow(Ai::Catalog::FoundationalFlow).to receive(:beta?).and_call_original
    allow(Ai::Catalog::FoundationalFlow).to receive(:beta?).with('workplan/v1').and_return(true)

    stub_application_setting(instance_level_ai_beta_features_enabled: false)
    expect(described_class.new(project).consumer_ids(['workplan/v1'])).to be_empty

    stub_application_setting(instance_level_ai_beta_features_enabled: true)
    expect(described_class.new(project).consumer_ids(['workplan/v1'])).to eq('workplan/v1' => consumer.id)
  end

  it 'loads the settings the flows need once, however many flows it resolves' do
    project.root_ancestor.ai_settings.update!(ai_catalog_restricted_to_group_hierarchy: true)
    flows = Array.new(3) do
      item = create(:ai_catalog_item, :flow, :public, organization: organization,
        project: create(:project, group: create(:group, parent: project.root_ancestor)))
      create(:ai_catalog_item_consumer, :child_item_consumer, project: project, item: item)
      item.id
    end

    control = ActiveRecord::QueryRecorder.new { described_class.new(project).consumer_ids(flows.first(1)) }

    expect { described_class.new(project).consumer_ids(flows) }
      .not_to exceed_query_limit(control).with_threshold(flows.size - 1)
  end

  it 'leaves out a deleted item' do
    deleted_flow = create(:ai_catalog_item, :flow, :public, organization: organization)
    create(:ai_catalog_item_consumer, :child_item_consumer, project: project, item: deleted_flow)
    deleted_flow.update_column(:deleted_at, Time.current)

    expect(resolver.consumer_ids([deleted_flow.id])).to be_empty
  end

  context 'when several items match a flow' do
    let_it_be(:other_organization) { create(:organization) }

    it 'finds the foundational flow item that the project enabled, whichever organization it is in' do
      stub_application_setting(instance_level_ai_beta_features_enabled: true)
      create(:ai_catalog_item, :flow, :public, organization: organization, foundational_flow_reference: 'workplan/v1')
      enabled = create(:ai_catalog_item, :flow, :public, organization: other_organization,
        foundational_flow_reference: 'workplan/v1')
      consumer = create(:ai_catalog_item_consumer, :child_item_consumer, project: project, item: enabled)

      expect(resolver.consumer_ids(['workplan/v1'])).to eq('workplan/v1' => consumer.id)
    end

    it 'finds the AI Catalog flow of that name that the project enabled' do
      create(:ai_catalog_item, :flow, :public, organization: organization, project: gitlab_project,
        name: 'Software Factory Relay')
      enabled = create(:ai_catalog_item, :flow, :public, organization: organization, project: gitlab_project,
        name: 'Software Factory Relay')
      consumer = create(:ai_catalog_item_consumer, :child_item_consumer, project: project, item: enabled)
      relay = definition_flow('relay', foundational: 'relay/v1', catalog_projects: %w[gitlab-org/gitlab],
        catalog_name: 'Software Factory Relay')

      expect(resolver.consumer_ids([relay])).to eq(relay => consumer.id)
    end
  end

  it 'returns nothing for no flows' do
    expect(resolver.consumer_ids([])).to eq({})
  end
end
