# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ai::DapFactory::PrepareService, :aggregate_failures, feature_category: :dap_triggers do
  include Ai::Catalog::TestHelpers

  let_it_be(:owner) { create(:user) }
  let_it_be(:developer) { create(:user) }
  let_it_be(:group) { create(:group, owners: owner, developers: developer) }
  let_it_be(:project) { create(:project, group: group) }
  let_it_be(:subscription_purchase) { create(:gitlab_subscription_add_on_purchase, :duo_core, :self_managed) }

  let_it_be_with_reload(:workplan_flow) do
    create(:ai_catalog_flow, :public, foundational_flow_reference: 'workplan/v1')
  end

  let_it_be(:workplan_flow_version) do
    create(:ai_catalog_flow_version, :released, item: workplan_flow, version: '1.0.0')
  end

  let_it_be_with_refind(:workplan_allowed) do
    create(:ai_catalog_enabled_foundational_flow, namespace: group, catalog_item: workplan_flow)
  end

  let(:current_user) { owner }
  let(:file) do
    { 'schema' => 2, 'name' => 'My factory', 'status' => { 'plan' => 'Planning' },
      'stages' => { 'plan' => { 'enabled' => true } } }
  end

  let(:version) { factory_version(file) }
  let(:service) { described_class.new(project: project, current_user: current_user, version: version) }

  before_all do
    create(:work_item_custom_status, namespace: group, name: 'Planning')
  end

  before do
    enable_ai_catalog
    stub_ee_application_setting(duo_features_enabled: true, instance_level_ai_beta_features_enabled: true)
    Ai::Setting.for_organization(project.organization).update!(duo_core_features_enabled: true)
  end

  def factory_version(file)
    configuration = Gitlab::Ai::DapFactory::ProjectConfiguration::Parsers.parse(file.to_yaml).configuration

    create(:ai_catalog_software_factory_version, :released,
      definition: Gitlab::Ai::DapFactory::ProjectConfiguration::V2::Parser.dump(configuration)
        .merge('system' => { 'definition_version' => 1 }))
  end

  def stub_flow_create_response(response)
    allow_next_instance_of(Ai::Catalog::ItemConsumers::CreateService) do |instance|
      allow(instance).to receive(:execute).and_return(response)
    end
  end

  describe '#check' do
    subject(:result) { service.check }

    it 'lists the foundational flows to turn on, and writes nothing' do
      expect { result }.not_to change { Ai::Catalog::ItemConsumer.count }
      expect(result).to be_success
      expect(result.payload).to eq(flows_to_turn_on: [workplan_flow], warnings: [])
    end

    it 'does not list a foundational flow that is already on in the project' do
      create(:ai_catalog_item_consumer, :child_item_consumer, project: project, item: workplan_flow)

      expect(result.payload[:flows_to_turn_on]).to be_empty
    end

    it 'returns the warnings of the project checks' do
      stub_feature_flags(ai_flow_trigger_chaining: false)

      expect(result).to be_success
      expect(result.payload[:warnings]).to contain_exactly(a_string_including('Flow chaining is off'))
    end

    context 'when the Software Factory is not available for the project' do
      before do
        stub_feature_flags(dap_software_factory: false)
      end

      it 'returns an error' do
        expect(result).to be_error
        expect(result.message).to contain_exactly('The Software Factory is not available for this project.')
      end
    end

    context 'when the user cannot manage flow triggers' do
      let(:current_user) { developer }

      it 'returns an error' do
        expect(result).to be_error
        expect(result.message).to contain_exactly(
          'You cannot manage flow triggers in this project. Check that GitLab Duo Agent Platform is turned on and ' \
            'that you have permission to manage flow triggers.'
        )
      end
    end

    context 'when the version cannot be read' do
      before do
        version.update_column(:schema_version, 99)
      end

      it 'returns an error' do
        expect(result).to be_error
        expect(result.message).to contain_exactly(
          'This Software Factory version cannot be read. Publish the Software Factory again.'
        )
      end
    end

    context 'when the project fails the checks' do
      let(:file) do
        { 'schema' => 2, 'name' => 'My factory', 'status' => { 'plan' => 'Unknown', 'review' => 'Planning' },
          'stages' => { 'plan' => { 'enabled' => true }, 'review' => { 'enabled' => true } } }
      end

      it 'returns every problem in one error, before it looks for the flows to turn on' do
        expect(result).to be_error
        expect(result.message).to contain_exactly(
          '"Unknown" is not a work item status in this project.',
          'auto_duo_code_review_enabled is not available for this project.',
          'duo_code_review_decisions_enabled is not available for this project.'
        )
      end
    end

    context 'when the top-level group does not allow a foundational flow' do
      before do
        workplan_allowed.destroy!
        create(:ai_catalog_enabled_foundational_flow, namespace: group)
      end

      it 'returns an error that names the flow' do
        expect(result).to be_error
        expect(result.message).to contain_exactly(
          "#{workplan_flow.name} is not allowed by the top-level group settings, so it cannot be turned on."
        )
      end

      it 'lists the item with the same reference that the group allows' do
        allowed_flow = create(:ai_catalog_flow, :public, foundational_flow_reference: 'workplan/v1')
        create(:ai_catalog_flow_version, :released, item: allowed_flow, version: '1.0.0')
        create(:ai_catalog_enabled_foundational_flow, namespace: group, catalog_item: allowed_flow)

        expect(result).to be_success
        expect(result.payload[:flows_to_turn_on]).to contain_exactly(allowed_flow)
      end
    end

    context 'when a foundational flow has no catalog item' do
      before do
        workplan_flow.update!(foundational_flow_reference: nil)
      end

      it 'returns an error that names the reference' do
        expect(result).to be_error
        expect(result.message).to contain_exactly('workplan/v1 is not available on this instance.')
      end
    end

    context 'when the user cannot turn on foundational flows' do
      before do
        stub_ability(current_user, project, create_ai_foundational_flow_item_consumer: false)
      end

      it 'returns an error that names the flows' do
        expect(result).to be_error
        expect(result.message).to contain_exactly(
          "The Software Factory needs #{workplan_flow.name} turned on, and you do not have permission to turn on " \
            'foundational flows in this project.'
        )
      end

      it 'does not need the permission when every flow is already on' do
        create(:ai_catalog_item_consumer, :child_item_consumer, project: project, item: workplan_flow)

        expect(result).to be_success
      end
    end

    context 'when the user cannot read a flow to turn on' do
      before do
        stub_ability(current_user, workplan_flow, read_ai_catalog_item: false)
      end

      it 'returns an error that names the flows' do
        expect(result).to be_error
        expect(result.message).to contain_exactly(
          "The Software Factory needs #{workplan_flow.name} turned on, and you do not have permission to turn on " \
            'foundational flows in this project.'
        )
      end
    end
  end

  describe '#turn_on_flows' do
    subject(:result) { service.turn_on_flows }

    it 'turns on each missing foundational flow in the project' do
      expect(result).to be_success
      expect(Ai::Catalog::ItemConsumer.for_projects(project).map(&:item)).to contain_exactly(workplan_flow)
    end

    it 'counts a flow that is already configured as turned on' do
      stub_flow_create_response(ServiceResponse.error(message: 'Already enabled', reason: :already_configured))

      expect(result).to be_success
    end

    it 'returns an error that names the flow when it cannot be turned on' do
      stub_flow_create_response(ServiceResponse.error(message: ['No permission']))

      expect(result).to be_error
      expect(result.message).to contain_exactly("#{workplan_flow.name} could not be turned on: No permission")
    end

    context 'when the check fails' do
      let(:current_user) { developer }

      it 'returns the check error and turns on no flow' do
        expect { result }.not_to change { Ai::Catalog::ItemConsumer.count }
        expect(result).to be_error
      end
    end
  end
end
