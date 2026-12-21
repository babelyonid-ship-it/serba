# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ai::FlowTriggers::FilterEvaluator, feature_category: :dap_triggers do
  let_it_be(:project) { create(:project) }

  let(:hook_scope) { :pipeline_hooks }
  let(:data) { { user: { id: 1 } } }

  subject(:evaluator) do
    described_class.new(flow_trigger: flow_trigger, hook_scope: hook_scope, data: data)
  end

  describe '#allowed?' do
    context 'when flow trigger has no filter and no precondition' do
      let(:flow_trigger) { build(:ai_flow_trigger, project: project, filter: {}) }

      it 'returns true' do
        expect(evaluator.allowed?).to be true
      end
    end

    context 'when filter is nil' do
      let(:flow_trigger) { build(:ai_flow_trigger, project: project, filter: nil) }

      it 'returns true' do
        expect(evaluator.allowed?).to be true
      end
    end

    context 'when flow trigger has a base filter' do
      let(:base_filter) do
        {
          'match' => 'all',
          'rules' => [{ 'field' => 'object_attributes.status', 'operator' => 'eq', 'value' => 'failed' }]
        }
      end

      let(:flow_trigger) do
        build(:ai_flow_trigger, project: project, filter: { 'pipeline_hooks' => base_filter })
      end

      context 'when the filter matches' do
        let(:data) { { object_attributes: { status: 'failed' } } }

        it 'returns true' do
          expect(evaluator.allowed?).to be true
        end
      end

      context 'when the filter does not match' do
        let(:data) { { object_attributes: { status: 'success' } } }

        it 'returns false' do
          expect(evaluator.allowed?).to be false
        end
      end

      context 'when the data is the real pipeline hook payload' do
        let_it_be(:pipeline) { create(:ci_pipeline, :failed, project: project) }

        let(:base_filter) do
          { 'rules' => [{ 'field' => 'object_attributes.status', 'operator' => 'in', 'value' => ['failed'] }] }
        end

        let(:data) { Gitlab::DataBuilder::Pipeline.build(pipeline) }

        it 'returns true' do
          expect(evaluator.allowed?).to be true
        end
      end
    end

    context 'when foundational flow has a precondition' do
      let_it_be(:item) { create(:ai_catalog_flow, :public, foundational_flow_reference: 'fix_pipeline/v1') }
      let_it_be(:item_consumer) { create(:ai_catalog_item_consumer, project: project, item: item) }

      let(:flow_trigger) do
        build(:ai_flow_trigger,
          project: project,
          config_path: nil,
          ai_catalog_item_consumer: item_consumer,
          event_types: [::Ai::FlowTrigger::EVENT_TYPES[:pipeline_hooks]])
      end

      context 'when the precondition is met' do
        let(:data) { { object_attributes: { status: 'failed' } } }

        it 'returns true' do
          expect(evaluator.allowed?).to be true
        end
      end

      context 'when the precondition is not met' do
        let(:data) { { object_attributes: { status: 'success' } } }

        it 'returns false' do
          expect(evaluator.allowed?).to be false
        end

        context 'when the event is not an event of the flow definition' do
          let(:hook_scope) { :merge_request_ready }

          it 'ignores the precondition' do
            expect(evaluator.allowed?).to be true
          end
        end
      end

      context 'when there is also a base filter' do
        let(:flow_trigger) do
          build(:ai_flow_trigger,
            project: project,
            config_path: nil,
            ai_catalog_item_consumer: item_consumer,
            event_types: [::Ai::FlowTrigger::EVENT_TYPES[:pipeline_hooks]],
            filter: {
              'pipeline_hooks' => {
                'match' => 'all',
                'rules' => [
                  { 'field' => 'object_attributes.source', 'operator' => 'eq', 'value' => 'push' }
                ]
              }
            })
        end

        context 'when both precondition and base filter match' do
          let(:data) { { object_attributes: { status: 'failed', source: 'push' } } }

          it 'returns true' do
            expect(evaluator.allowed?).to be true
          end
        end

        context 'when precondition matches but base filter does not' do
          let(:data) { { object_attributes: { status: 'failed', source: 'web' } } }

          it 'returns false' do
            expect(evaluator.allowed?).to be false
          end
        end

        context 'when base filter matches but precondition does not' do
          let(:data) { { object_attributes: { status: 'success', source: 'push' } } }

          it 'returns false' do
            expect(evaluator.allowed?).to be false
          end
        end
      end
    end

    context 'when a flow declares triggers and the event is not one of them' do
      let_it_be(:item) { create(:ai_catalog_flow, :public, foundational_flow_reference: 'bl_security/experimental') }
      let_it_be(:item_consumer) { create(:ai_catalog_item_consumer, project: project, item: item) }

      let(:hook_scope) { :merge_request_ready }
      let(:data) { {} }
      let(:flow_trigger) do
        build(:ai_flow_trigger,
          project: project,
          config_path: nil,
          ai_catalog_item_consumer: item_consumer,
          event_types: [::Ai::FlowTrigger::EVENT_TYPES[:merge_request_ready]])
      end

      it 'ignores the precondition' do
        expect(evaluator.allowed?).to be true
      end
    end

    context 'when a factory manages the flow trigger' do
      let_it_be(:factory) { create(:ai_catalog_item_consumer, :for_software_factory, project: project) }

      let(:definition) { instance_double(Gitlab::Ai::DapFactory::Definition, version: 3, minimum_version: 2) }
      let(:flow_trigger) do
        build(:ai_flow_trigger, project: project, filter: {}, factory_consumer: factory, factory_key: 'build',
          factory_definition_version: definition_version)
      end

      before do
        allow(Gitlab::Ai::DapFactory::Definition).to receive(:current).and_return(definition)
      end

      context 'when it was built from a definition below the minimum version' do
        let(:definition_version) { 1 }

        it 'returns false' do
          expect(evaluator.allowed?).to be false
        end

        it 'runs no query' do
          flow_trigger.save!
          stored_trigger = Ai::FlowTrigger.find(flow_trigger.id)
          stored_evaluator = described_class.new(flow_trigger: stored_trigger, hook_scope: hook_scope, data: data)

          expect { stored_evaluator.allowed? }.not_to exceed_query_limit(0)
        end
      end

      context 'when it was built from the minimum version' do
        let(:definition_version) { 2 }

        it 'returns true' do
          expect(evaluator.allowed?).to be true
        end
      end
    end

    context 'when no factory manages the flow trigger' do
      let(:flow_trigger) { build(:ai_flow_trigger, project: project, filter: {}) }

      it 'does not load the factory definition' do
        expect(Gitlab::Ai::DapFactory::Definition).not_to receive(:current)

        expect(evaluator.allowed?).to be true
      end
    end
  end

  describe '#rejection_reason' do
    let(:event_filter) do
      { 'pipeline_hooks' => { 'match' => 'all',
                              'rules' => [{ 'field' => 'object_attributes.source', 'operator' => 'eq',
                                            'value' => 'push' }] } }
    end

    context 'when the trigger has a base filter' do
      let(:flow_trigger) { build(:ai_flow_trigger, project: project, filter: event_filter) }

      context 'when the filter matches' do
        let(:data) { { object_attributes: { source: 'push' } } }

        it { expect(evaluator.rejection_reason).to be_nil }
      end

      context 'when the filter does not match' do
        let(:data) { { object_attributes: { source: 'web' } } }

        it { expect(evaluator.rejection_reason).to eq(:filter_not_matched) }
      end
    end

    context 'when the foundational flow has a precondition' do
      let_it_be(:item) { create(:ai_catalog_flow, :public, foundational_flow_reference: 'fix_pipeline/v1') }
      let_it_be(:item_consumer) { create(:ai_catalog_item_consumer, project: project, item: item) }

      let(:flow_trigger) do
        build(:ai_flow_trigger,
          project: project,
          config_path: nil,
          ai_catalog_item_consumer: item_consumer,
          event_types: [::Ai::FlowTrigger::EVENT_TYPES[:pipeline_hooks]],
          filter: event_filter)
      end

      context 'when the precondition and the filter match' do
        let(:data) { { object_attributes: { status: 'failed', source: 'push' } } }

        it { expect(evaluator.rejection_reason).to be_nil }
      end

      context 'when only the precondition does not match' do
        let(:data) { { object_attributes: { status: 'success', source: 'push' } } }

        it { expect(evaluator.rejection_reason).to eq(:precondition_not_met) }
      end

      context 'when only the filter does not match' do
        let(:data) { { object_attributes: { status: 'failed', source: 'web' } } }

        it { expect(evaluator.rejection_reason).to eq(:filter_not_matched) }
      end

      context 'when neither matches' do
        let(:data) { { object_attributes: { status: 'success', source: 'web' } } }

        it { expect(evaluator.rejection_reason).to eq(:precondition_not_met) }
      end
    end

    context 'when a factory trigger was built from a definition below the minimum version' do
      let_it_be(:factory) { create(:ai_catalog_item_consumer, :for_software_factory, project: project) }

      let(:definition) { instance_double(Gitlab::Ai::DapFactory::Definition, version: 3, minimum_version: 2) }
      let(:flow_trigger) do
        build(:ai_flow_trigger, project: project, filter: {}, factory_consumer: factory, factory_key: 'build',
          factory_definition_version: 1)
      end

      before do
        allow(Gitlab::Ai::DapFactory::Definition).to receive(:current).and_return(definition)
      end

      it { expect(evaluator.rejection_reason).to eq(:stale_factory_trigger) }
    end
  end
end
