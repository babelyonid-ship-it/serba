# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ai::Catalog::FoundationalFlows::ContainerFlows, feature_category: :duo_agent_platform do
  let_it_be_with_reload(:namespace) { create(:group) }
  let_it_be_with_reload(:project) { create(:project, group: namespace) }

  describe '#available?' do
    let(:stage_check_available) { true }

    subject { described_class.new(container).available? }

    before do
      allow(::Gitlab::Llm::StageCheck).to receive(:available?)
        .with(container, :foundational_flows).and_return(stage_check_available)
    end

    shared_examples 'foundational flows availability' do |settings|
      context 'when duo_foundational_flows_enabled is false' do
        before do
          container.public_send(settings).update!(duo_foundational_flows_enabled: false)
        end

        it { is_expected.to be(false) }
      end

      context 'when duo_foundational_flows_enabled is true' do
        before do
          container.public_send(settings).update!(duo_foundational_flows_enabled: true)
        end

        context 'when StageCheck returns false' do
          let(:stage_check_available) { false }

          it { is_expected.to be(false) }
        end

        context 'when StageCheck returns true' do
          it { is_expected.to be(true) }
        end
      end
    end

    context 'with a project' do
      let(:container) { project }

      it_behaves_like 'foundational flows availability', :project_setting
    end

    context 'with a namespace' do
      let(:container) { namespace }

      it_behaves_like 'foundational flows availability', :namespace_settings
    end
  end

  describe '#enabled?' do
    let_it_be(:catalog_item) do
      create(:ai_catalog_item, :with_foundational_flow_reference, foundational_flow_reference: 'workplan/v1')
    end

    let(:flow) { ::Ai::Catalog::FoundationalFlow.workplan_v1 }
    let(:foundational_flows_enabled) { true }

    subject { described_class.new(project).enabled?(flow) }

    before do
      allow(project).to receive(:duo_foundational_flows_enabled).and_return(foundational_flows_enabled)
    end

    context 'when the flow is turned on for the container' do
      before do
        create(:ai_catalog_enabled_foundational_flow, :for_project, project: project, catalog_item: catalog_item)
      end

      it { is_expected.to be(true) }

      context 'when duo foundational flows are disabled' do
        let(:foundational_flows_enabled) { false }

        it { is_expected.to be(false) }
      end
    end

    context 'when the flow is not turned on for the container' do
      it { is_expected.to be(false) }
    end

    context 'when the flow has no catalog item' do
      let(:flow) { ::Ai::Catalog::FoundationalFlow.code_review_v1 }

      it { is_expected.to be(false) }
    end

    context 'when the flow is nil' do
      let(:flow) { nil }

      it { is_expected.to be(false) }
    end
  end

  describe '#references' do
    let_it_be(:catalog_item_1) do
      create(:ai_catalog_item, :with_foundational_flow_reference, foundational_flow_reference: 'code_review/v1')
    end

    let_it_be(:catalog_item_2) do
      create(:ai_catalog_item, :with_foundational_flow_reference, foundational_flow_reference: 'bug_triage/v1')
    end

    subject(:references) { described_class.new(project).references }

    context 'when duo foundational flows are disabled' do
      before do
        allow(project).to receive(:duo_foundational_flows_enabled).and_return(false)
        create(:ai_catalog_enabled_foundational_flow, :for_project, project: project, catalog_item: catalog_item_1)
      end

      it { is_expected.to eq([]) }
    end

    context 'when duo foundational flows are enabled' do
      before do
        allow(project).to receive(:duo_foundational_flows_enabled).and_return(true)
      end

      it 'returns the references of the enabled foundational flows' do
        create(:ai_catalog_enabled_foundational_flow, :for_project, project: project, catalog_item: catalog_item_1)
        create(:ai_catalog_enabled_foundational_flow, :for_project, project: project, catalog_item: catalog_item_2)

        expect(references).to contain_exactly('code_review/v1', 'bug_triage/v1')
      end

      it 'returns an empty array when no foundational flows are enabled' do
        expect(references).to eq([])
      end
    end
  end
end
