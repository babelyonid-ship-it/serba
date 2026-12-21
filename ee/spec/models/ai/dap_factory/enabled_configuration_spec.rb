# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ai::DapFactory::EnabledConfiguration, feature_category: :dap_triggers do
  let_it_be(:project) { create(:project, :in_group) }
  let_it_be(:item) do
    create(:ai_catalog_software_factory, :restricted, project: project,
      versions: build_list(:ai_catalog_software_factory_version, 1, :released, item: nil, version: '1.0.0'))
  end

  describe '.for_project' do
    let(:consumer_enabled) { true }

    subject(:enabled_configuration) { described_class.for_project(project) }

    before do
      create(:ai_catalog_item_consumer, project: project, item: item, enabled: consumer_enabled)
    end

    it 'reads the configuration of the pinned version', :aggregate_failures do
      expect(enabled_configuration.consumer.item).to eq(item)
      expect(enabled_configuration).to be_readable
      expect(enabled_configuration.configuration.name).to eq('My factory')
    end

    context 'when the pinned version does not exist' do
      before do
        Ai::Catalog::ItemConsumer.find_by(project: project).update_column(:pinned_version_prefix, '9.9.9')
        allow(Gitlab::ErrorTracking).to receive(:track_and_raise_for_dev_exception)
      end

      it 'is not readable' do
        expect(enabled_configuration).not_to be_readable
      end
    end

    context 'when no parser reads the pinned version' do
      before do
        Ai::Catalog::ItemVersion.where(item: item).update_all(schema_version: 99)
      end

      it 'is not readable' do
        expect(enabled_configuration).not_to be_readable
      end
    end

    context 'when the Software Factory is not enabled in the project' do
      let(:consumer_enabled) { false }

      it { is_expected.to be_nil }
    end

    context 'when ai_catalog_dap_factories is disabled' do
      before do
        stub_feature_flags(ai_catalog_dap_factories: false)
      end

      it { is_expected.to be_nil }
    end
  end
end
