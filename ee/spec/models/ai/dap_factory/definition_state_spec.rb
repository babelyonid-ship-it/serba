# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ai::DapFactory::DefinitionState, feature_category: :dap_triggers do
  let(:definition) { instance_double(Gitlab::Ai::DapFactory::Definition, version: 3, minimum_version: 2) }

  def state(recorded_version)
    described_class.new(recorded_version: recorded_version, definition: definition)
  end

  describe '.for' do
    let_it_be(:project) { create(:project) }
    let_it_be(:factory) { create(:ai_catalog_item_consumer, :for_software_factory, project: project) }
    let_it_be(:other_factory) do
      create(:ai_catalog_item_consumer, :for_software_factory, project: create(:project))
    end

    def create_managed_trigger(consumer, key, version)
      create(:ai_flow_trigger, project: consumer.project, factory_consumer: consumer, factory_key: key,
        factory_definition_version: version)
    end

    it 'records the oldest version the factory built its triggers from', :aggregate_failures do
      create_managed_trigger(factory, 'triage', 3)
      create_managed_trigger(factory, 'build', 1)
      create_managed_trigger(other_factory, 'build', 0)
      create(:ai_flow_trigger, project: project)

      result = described_class.for(factory, definition: definition)

      expect(result.recorded_version).to eq(1)
      expect(result.current_version).to eq(3)
      expect(result.minimum_version).to eq(2)
    end

    it 'records no version for a factory that has built no triggers' do
      expect(described_class.for(factory, definition: definition).recorded_version).to be_nil
    end

    it 'reads the current definition by default' do
      allow(Gitlab::Ai::DapFactory::Definition).to receive(:current).and_return(definition)

      expect(described_class.for(factory).current_version).to eq(3)
    end
  end

  describe '#update_available? and #must_update?' do
    using RSpec::Parameterized::TableSyntax

    where(:recorded_version, :update_available, :must_update) do
      nil | false | false
      1   | true  | true
      2   | true  | false
      3   | false | false
      4   | false | false
    end

    with_them do
      it 'compares the recorded version with the current and minimum versions', :aggregate_failures do
        expect(state(recorded_version).update_available?).to be(update_available)
        expect(state(recorded_version).must_update?).to be(must_update)
      end
    end
  end
end
