# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::Ai::DapFactory::ProjectConfiguration::ProjectChecker, :aggregate_failures,
  feature_category: :dap_triggers do
  using RSpec::Parameterized::TableSyntax

  let_it_be_with_reload(:project) { create(:project, :in_group) }
  let_it_be(:root) { project.root_ancestor }
  let_it_be(:organization) { project.organization }
  let_it_be(:flow) { create(:ai_catalog_item, :flow, :public, organization: organization) }
  let_it_be(:relay_definition) { Gitlab::Ai::DapFactory::Definition.current.flow('relay') }
  let_it_be_with_refind(:duo_enterprise) do
    create(:gitlab_subscription_add_on_purchase, :duo_enterprise, :self_managed)
  end

  let_it_be_with_reload(:relay_consumer) do
    group_path, project_path = relay_definition.catalog_projects.first.split('/')
    relay = create(:ai_catalog_item, :flow, :public, organization: organization,
      project: create(:project, group: create(:group, path: group_path), path: project_path),
      name: relay_definition.catalog_name)
    create(:ai_catalog_item_consumer, :child_item_consumer, project: project, item: relay)
  end

  let(:definition) { Gitlab::Ai::DapFactory::Definition.current }

  before_all do
    create(:ai_catalog_item_consumer, :child_item_consumer, project: project, item: flow)
    project.project_setting.update!(auto_duo_code_review_enabled: true, duo_code_review_decisions_enabled: true)

    ['In dev', 'In review', 'Approved'].each do |name|
      create(:work_item_custom_status, namespace: root, name: name)
    end
  end

  before do
    stub_ee_application_setting(duo_features_enabled: true, instance_level_ai_beta_features_enabled: true)
    allow(Gitlab::Llm::StageCheck).to receive(:available?).and_return(true)
  end

  def checker(yaml)
    configuration = Gitlab::Ai::DapFactory::ProjectConfiguration::Parsers.parse("schema: 2\nname: D\n#{yaml}")
      .configuration

    described_class.new(configuration, project, definition: definition)
  end

  def check(yaml)
    checker(yaml).check
  end

  def build_with_flow(value)
    check("status: { build: In dev }\nstages: { build: { enabled: true, flow: '#{value}' } }\n")
  end

  def stub_registered_relay(available: true)
    relay = instance_double(Ai::Catalog::FoundationalFlow, foundational_flow_reference: 'relay/v1')
    allow(relay).to receive(:available_for?).and_return(available)
    allow(Ai::Catalog::FoundationalFlow).to receive(:find_by_reference).and_call_original
    allow(Ai::Catalog::FoundationalFlow).to receive(:find_by_reference).with('relay/v1').and_return(relay)
  end

  context 'with statuses and flows the project has' do
    let(:yaml) do
      <<~YAML
        status: { build: In dev, review: In review, plan_approved: Approved }
        stages:
          build: { enabled: true, flow: #{flow.id} }
          review: { enabled: true, flow: developer/v1 }
      YAML
    end

    it 'returns the configuration' do
      result = check(yaml)

      expect(result).to be_valid
      expect(result.warnings).to be_empty
      expect(result.configuration.stage('build').flow).to eq(flow.id)
    end
  end

  describe 'statuses' do
    where(:yaml, :path, :status, :match) do
      "status: { build: Shipped }\nstages: { build: { enabled: true, manual: true } }\n" | 'status.build' |
        'Shipped' | nil
      "status: { build: in dev }\nstages: { build: { enabled: true, manual: true } }\n" | 'status.build' |
        'in dev' | 'In dev'
      "status: { plan_approved: Shipped }\n" | 'status.plan_approved' | 'Shipped' | nil
    end

    with_them do
      let(:message) do
        if match
          format(s_('DapSoftwareFactory|"%{status}" is not a work item status in this project. ' \
            'Did you mean "%{match}"?'), status: status, match: match)
        else
          format(s_('DapSoftwareFactory|"%{status}" is not a work item status in this project.'), status: status)
        end
      end

      it 'reports the unknown status' do
        result = check(yaml)

        expect(result.configuration).to be_nil
        expect(result.errors).to contain_exactly(have_attributes(path: path, code: :unknown_status, message: message))
      end
    end

    it 'does not check the status of a disabled stage' do
      expect(check("status: { build: Shipped }\n")).to be_valid
    end
  end

  describe 'a custom flow the project has not enabled' do
    shared_examples 'a flow that is not enabled' do
      it 'gives one answer, whether the item exists or not' do
        result = build_with_flow(item_id)

        expect(result.errors).to contain_exactly(have_attributes(path: 'stages.build.flow', code: :flow_not_enabled,
          message: format(s_('DapSoftwareFactory|%{flow} cannot run in this project. Turn it on in this project, ' \
            'and check that the AI Catalog settings of the top-level group allow it. Flows that are on based on ' \
            'group inheritance cannot be used in a stage.'), flow: item_id)))
      end
    end

    context 'with a public flow the project has not enabled' do
      let(:item_id) { create(:ai_catalog_item, :flow, :public, organization: organization).id }

      it_behaves_like 'a flow that is not enabled'
    end

    context 'with a flow the project has, but disabled' do
      let(:item_id) do
        item = create(:ai_catalog_item, :flow, :public, organization: organization)
        create(:ai_catalog_item_consumer, :child_item_consumer, project: project, item: item, enabled: false)
        item.id
      end

      it_behaves_like 'a flow that is not enabled'
    end

    context 'with a flow the group enabled through inheritance' do
      let(:item_id) do
        item = create(:ai_catalog_item, :flow, :public, organization: organization)
        create(:ai_catalog_item_consumer, :inheritance, group: root, item: item)
        item.id
      end

      it_behaves_like 'a flow that is not enabled'
    end

    context 'with a private item of another project that is not a flow' do
      let(:item_id) { create(:ai_catalog_item, :agent, :private, project: create(:project, :in_group)).id }

      it_behaves_like 'a flow that is not enabled'
    end

    context 'with a deleted flow' do
      let(:item_id) { create(:ai_catalog_item, :flow, :public, :soft_deleted, organization: organization).id }

      it_behaves_like 'a flow that is not enabled'
    end

    context 'with an ID that does not exist' do
      let(:item_id) { non_existing_record_id }

      it_behaves_like 'a flow that is not enabled'
    end

    context 'with an external agent the project enabled, when external agents are turned off for the group' do
      let(:item_id) do
        item = create(:ai_catalog_item, :third_party_flow, :public, organization: organization)
        create(:ai_catalog_item_consumer, :child_item_consumer, project: project, item: item)
        project.root_ancestor.namespace_settings.update!(duo_external_agents_enabled: false)
        item.id
      end

      it_behaves_like 'a flow that is not enabled'
    end

    context 'with an external agent the project enabled, without the third-party flows add-on' do
      let(:item_id) do
        item = create(:ai_catalog_item, :third_party_flow, :public, organization: organization)
        create(:ai_catalog_item_consumer, :child_item_consumer, project: project, item: item)
        allow(Gitlab::Llm::StageCheck).to receive(:available?)
          .with(anything, :ai_catalog_third_party_flows).and_return(false)
        item.id
      end

      it_behaves_like 'a flow that is not enabled'
    end

    context 'with a beta foundational flow the project enabled, on GitLab.com', :saas_gitlab_com_subscriptions do
      let(:item_id) do
        item = create(:ai_catalog_item, :flow, :public, organization: organization,
          foundational_flow_reference: 'recommend_reviewers/v1')
        create(:ai_catalog_item_consumer, :child_item_consumer, project: project, item: item)
        item.id
      end

      before do
        allow(Ai::Catalog::FoundationalFlow).to receive(:beta?).and_call_original
        allow(Ai::Catalog::FoundationalFlow).to receive(:beta?).with('recommend_reviewers/v1')
          .and_return(true)
      end

      it 'accepts it when the top-level group turned on beta features' do
        project.root_ancestor.namespace_settings.update!(experiment_features_enabled: true)

        expect(build_with_flow(item_id).errors).not_to include(have_attributes(code: :flow_not_enabled))
      end

      context 'when the top-level group has not turned on beta features' do
        before do
          project.root_ancestor.namespace_settings.update!(experiment_features_enabled: false)
        end

        it_behaves_like 'a flow that is not enabled'
      end
    end

    it 'rejects a custom flow the project enabled when custom flows are turned off for the group' do
      project.root_ancestor.namespace_settings.update!(duo_custom_flows_enabled: false)

      expect(build_with_flow(flow.id).errors)
        .to include(have_attributes(path: 'stages.build.flow', code: :flow_not_enabled))
    end

    it 'rejects a flow of another top-level group when the AI Catalog is confined to the group hierarchy' do
      item = create(:ai_catalog_item, :flow, :public, organization: organization,
        project: create(:project, group: create(:group)))
      create(:ai_catalog_item_consumer, :child_item_consumer, project: project, item: item)
      project.root_ancestor.ai_settings.update!(ai_catalog_restricted_to_group_hierarchy: true)

      expect(build_with_flow(item.id).errors)
        .to include(have_attributes(path: 'stages.build.flow', code: :flow_not_enabled))
    end

    context 'when ai_catalog_group_inherited_consumers is disabled' do
      before do
        stub_feature_flags(ai_catalog_group_inherited_consumers: false)
      end

      it 'asks to turn the flow on in the AI Catalog' do
        result = build_with_flow(non_existing_record_id)

        expect(result.errors).to contain_exactly(have_attributes(code: :flow_not_enabled,
          message: format(s_('DapSoftwareFactory|%{flow} cannot run in this project. Turn it on in the AI Catalog, ' \
            'and check that the AI Catalog settings of the top-level group allow it.'), flow: non_existing_record_id)))
      end
    end
  end

  it 'accepts an enabled third-party flow' do
    item = create(:ai_catalog_item, :third_party_flow, :public, organization: organization)
    create(:ai_catalog_item_consumer, :child_item_consumer, project: project, item: item)

    expect(build_with_flow(item.id)).to be_valid
  end

  it 'rejects an enabled item that is not a flow' do
    agent = create(:ai_catalog_item_consumer, project: project)

    expect(build_with_flow(agent.ai_catalog_item_id).errors)
      .to contain_exactly(have_attributes(path: 'stages.build.flow', code: :not_a_flow))
  end

  describe 'foundational flows' do
    where(:reference, :codes) do
      'developer/v1'                         | []
      'resolve_dependency_bump/experimental' | []
      'nope/v1'                              | [:unknown_foundational_flow]
    end

    with_them do
      before do
        stub_licensed_features(ai_features: true)
        [Ai::Catalog::FoundationalFlow.developer_v1, Ai::Catalog::FoundationalFlow.resolve_dependency_bump_v1]
          .each { |flow| allow(flow).to receive(:available_for?).with(root).and_return(true) }
      end

      it 'needs the flow to exist' do
        expect(build_with_flow(reference).errors.map(&:code)).to eq(codes)
      end
    end
  end

  it 'rejects a foundational flow that is not available for the top-level group' do
    allow(Ai::Catalog::FoundationalFlow.developer_v1).to receive(:available_for?).with(root).and_return(false)

    expect(build_with_flow('developer/v1').errors).to contain_exactly(
      have_attributes(path: 'stages.build.flow', code: :foundational_flow_unavailable,
        message: 'developer/v1 is not available for this project, so Build cannot run it. Use another flow.')
    )
  end

  it 'does not check the flow of a disabled stage' do
    expect(check("stages: { build: { enabled: false, flow: nope/v1 } }\n")).to be_valid
  end

  it 'looks up the items and consumers once for stages that share a flow' do
    build_with_flow(flow.id)
    one = ActiveRecord::QueryRecorder.new { build_with_flow(flow.id) }
    shared = ActiveRecord::QueryRecorder.new do
      check("status: { plan: In dev, build: In review }\n" \
        "stages: { plan: { enabled: true, flow: #{flow.id} }, build: { enabled: true, flow: #{flow.id} } }\n")
    end

    expect(shared.count).to eq(one.count)
  end

  describe 'fix_loop_not_applied' do
    def review_with_flow(value)
      check("status: { review: In review }\nstages: { review: { enabled: true, flow: '#{value}' } }\n")
    end

    it 'warns when Review runs a foundational flow that is not Developer' do
      expect(review_with_flow('fix_pipeline/v1').warnings)
        .to contain_exactly(have_attributes(path: 'stages.review.flow', code: :fix_loop_not_applied))
    end

    it 'warns when Review runs a custom flow' do
      expect(review_with_flow(flow.id).warnings)
        .to contain_exactly(have_attributes(path: 'stages.review.flow', code: :fix_loop_not_applied))
    end

    it 'does not warn for Developer' do
      expect(review_with_flow('developer/v1').warnings).to be_empty
    end
  end

  describe 'definition flows' do
    it 'refuses a default flow that is not available, and names the Stage' do
      stub_feature_flags(workplan: false)

      expect(check("status: { plan: In dev }\nstages: { plan: { enabled: true } }\n").errors)
        .to contain_exactly(have_attributes(path: 'stages.plan', code: :foundational_flow_unavailable,
          message: format(s_('DapSoftwareFactory|%{flow} is not available for this project, so %{stage} cannot ' \
            'run it. Use another flow.'), flow: 'workplan/v1', stage: 'Plan')))
    end

    it 'refuses an unavailable default flow for each Stage that runs it' do
      allow(Ai::Catalog::FoundationalFlow.developer_v1).to receive(:available_for?).with(root).and_return(false)
      yaml = "status: { build: In dev, review: In review }\n" \
        "stages: { build: { enabled: true }, review: { enabled: true } }\n"

      expect(check(yaml).errors.select { |error| error.code == :foundational_flow_unavailable }.map(&:path))
        .to contain_exactly('stages.build', 'stages.review')
    end

    it 'refuses a fixed trigger flow that is not available' do
      stub_registered_relay(available: false)

      expect(build_with_flow('developer/v1').errors)
        .to contain_exactly(have_attributes(path: 'stages.build', code: :foundational_flow_unavailable,
          message: format(s_('DapSoftwareFactory|%{flow} is not available for this project.'), flow: 'relay/v1')))
    end

    context 'when the definition flow falls back to an AI Catalog flow' do
      it 'refuses it when it is not turned on in the project' do
        relay_consumer.update!(enabled: false)

        expect(build_with_flow('developer/v1').errors).to contain_exactly(
          have_attributes(path: 'stages.build', code: :flow_not_enabled,
            message: format(s_('DapSoftwareFactory|%{flow} cannot run in this project. Turn it on in the AI ' \
              'Catalog, and check that the AI Catalog settings of the top-level group allow it.'),
              flow: relay_definition.catalog_name)))
      end

      it 'refuses it with the same answer when it is turned on but the AI Catalog is confined to the group' do
        project.root_ancestor.ai_settings.update!(ai_catalog_restricted_to_group_hierarchy: true)

        expect(build_with_flow('developer/v1').errors).to contain_exactly(
          have_attributes(path: 'stages.build', code: :flow_not_enabled,
            message: format(s_('DapSoftwareFactory|%{flow} cannot run in this project. Turn it on in the AI ' \
              'Catalog, and check that the AI Catalog settings of the top-level group allow it.'),
              flow: relay_definition.catalog_name)))
      end

      it 'accepts it when it exists and is turned on in the project' do
        expect(build_with_flow('developer/v1').errors).not_to include(
          have_attributes(code: :flow_not_enabled),
          have_attributes(code: :custom_flows_disabled))
      end

      it 'accepts it when only the Relay of the second listed project is turned on' do
        relay_consumer.update!(enabled: false)
        group_path, project_path = relay_definition.catalog_projects.second.split('/')
        second_relay = create(:ai_catalog_item, :flow, :public, organization: organization,
          project: create(:project, group: create(:group, path: group_path), path: project_path),
          name: relay_definition.catalog_name)
        create(:ai_catalog_item_consumer, :child_item_consumer, project: project, item: second_relay)

        expect(build_with_flow('developer/v1').errors).not_to include(have_attributes(code: :flow_not_enabled))
      end

      it 'refuses it when custom flows are turned off for the group, even when it is turned on' do
        project.root_ancestor.namespace_settings.update!(duo_custom_flows_enabled: false)

        expect(build_with_flow('developer/v1').errors).to contain_exactly(
          have_attributes(path: 'stages.build', code: :custom_flows_disabled))
      end

      context 'when the definition names only the AI Catalog flow' do
        let(:definition) do
          data = YAML.safe_load_file(File.join(Gitlab::Ai::DapFactory::Definition::DIRECTORY, 'v1.yml'))
          data['flows']['relay'].delete('foundational')
          Gitlab::Ai::DapFactory::Definition.new(data)
        end

        it 'refuses it when it is not turned on in the project' do
          relay_consumer.update!(enabled: false)

          expect(build_with_flow('developer/v1').errors).to contain_exactly(
            have_attributes(path: 'stages.build', code: :flow_not_enabled))
        end
      end
    end

    context 'when a definition flow is not a foundational flow and has no AI Catalog flow' do
      let(:definition) do
        data = YAML.safe_load_file(File.join(Gitlab::Ai::DapFactory::Definition::DIRECTORY, 'v1.yml'))
        Gitlab::Ai::DapFactory::Definition.new(
          data.deep_merge('flows' => { 'generate_workplan' => { 'foundational' => 'unknown/v1' } }))
      end

      it 'returns an error' do
        expect(check("status: { plan: In dev }\nstages: { plan: { enabled: true } }\n").errors)
          .to contain_exactly(have_attributes(path: 'stages.plan', code: :unknown_flow))
      end
    end
  end

  describe 'review settings' do
    let(:yaml) { "status: { review: In review }\nstages: { review: { enabled: true } }\n" }

    where(:available, :locked, :code) do
      true  | false | :setting_off
      true  | true  | :setting_locked
      false | false | :setting_unavailable
    end

    with_them do
      before do
        project.project_setting.update!(auto_duo_code_review_enabled: false, duo_code_review_decisions_enabled: false)
        stub_application_setting(lock_auto_duo_code_review_enabled: locked,
          lock_duo_code_review_decisions_enabled: locked)
        duo_enterprise.destroy! unless available
      end

      it 'refuses each setting that is off' do
        expect(check(yaml).errors).to contain_exactly(
          have_attributes(path: 'stages.review', code: code,
            message: a_string_including('auto_duo_code_review_enabled')),
          have_attributes(path: 'stages.review', code: code,
            message: a_string_including('duo_code_review_decisions_enabled')))
      end
    end

    it 'judges each setting on its own' do
      project.project_setting.update!(auto_duo_code_review_enabled: true, duo_code_review_decisions_enabled: false)

      expect(check(yaml).errors).to contain_exactly(
        have_attributes(path: 'stages.review', code: :setting_off,
          message: a_string_including('duo_code_review_decisions_enabled')))
    end

    it 'does not need the settings when Review runs no flow' do
      project.project_setting.update!(auto_duo_code_review_enabled: false, duo_code_review_decisions_enabled: false)

      expect(check("status: { review: In review }\nstages: { review: { enabled: true, manual: true } }\n"))
        .to be_valid
    end
  end

  describe '#flows_to_turn_on' do
    let(:yaml) do
      "status: { plan: In dev, build: In review }\n" \
        "stages: { plan: { enabled: true }, build: { enabled: true }, review: { enabled: true, flow: #{flow.id} } }\n"
    end

    it 'lists the foundational flows that are not turned on, once each' do
      expect(checker(yaml).flows_to_turn_on).to contain_exactly('workplan/v1', 'developer/v1')
    end

    it 'leaves out a flow that is turned on in the project' do
      developer = create(:ai_catalog_item, :flow, :public, organization: organization,
        foundational_flow_reference: 'developer/v1')
      create(:ai_catalog_item_consumer, :child_item_consumer, project: project, item: developer)

      expect(checker(yaml).flows_to_turn_on).to contain_exactly('workplan/v1')
    end

    it 'turns on the foundational flow of a catalog fallback once the instance registers it' do
      stub_registered_relay

      expect(checker(yaml).flows_to_turn_on).to contain_exactly('workplan/v1', 'developer/v1', 'relay/v1')
    end

    it 'lists a foundational flow a stage picks by reference' do
      yaml = "status: { build: In dev }\nstages: { build: { enabled: true, flow: developer/v1 } }\n"

      expect(checker(yaml).flows_to_turn_on).to contain_exactly('developer/v1')
    end

    it 'lists a flow once when one stage picks it and another runs it by default' do
      yaml = "status: { build: In dev, review: In review }\n" \
        "stages: { build: { enabled: true, flow: developer/v1 }, review: { enabled: true } }\n"

      expect(checker(yaml).flows_to_turn_on).to contain_exactly('developer/v1')
    end
  end

  describe 'chaining_off' do
    let(:yaml) do
      "status: { build: In dev, review: In review }\nstages: { build: { enabled: true }, review: { enabled: true } }\n"
    end

    it 'warns for each stage that moves work on, and for Review' do
      stub_feature_flags(ai_flow_trigger_chaining: false)

      expect(check(yaml).warnings).to contain_exactly(
        have_attributes(path: 'stages.build', code: :chaining_off),
        have_attributes(path: 'stages.review', code: :chaining_off))
    end

    it 'does not warn for a stage with a checkpoint, or for Review when it runs no flow' do
      stub_feature_flags(ai_flow_trigger_chaining: false)

      expect(check("status: { build: In dev }\nstages: { build: { enabled: true, checkpoint: true } }\n").warnings)
        .to be_empty
    end

    it 'does not warn when chaining is on' do
      expect(check(yaml).warnings).to be_empty
    end
  end
end
