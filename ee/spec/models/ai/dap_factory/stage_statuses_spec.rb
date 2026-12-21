# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ai::DapFactory::StageStatuses, feature_category: :dap_triggers do
  let_it_be(:group) { create(:group) }
  let_it_be(:project) { create(:project, group: group) }

  let(:file_content) { nil }
  let(:file_validation) do
    Gitlab::Ai::DapFactory::Validator.new(content: file_content, project: project).execute if file_content
  end

  subject(:statuses) { described_class.new(project) }

  before do
    stub_licensed_features(work_item_status: true)
    allow_next_instance_of(Ai::DapFactory::ConfigurationFile, project) do |file|
      allow(file).to receive(:sync_validation).and_return(file_validation)
    end
  end

  def stage_settings(**stages)
    stages.transform_values do |value|
      { 'enabled' => true, 'manual' => false, 'checkpoint' => false, 'mark_merge_requests_ready' => false }
        .merge(value)
    end
  end

  def create_version(definition_status:, stages:)
    definition = { 'schema' => 2, 'name' => 'My factory', 'status' => definition_status, 'stages' => stages,
                   'system' => { 'definition_version' => 1 }, 'yaml_definition' => "schema: 2\nname: My factory\n" }
    item = create(:ai_catalog_software_factory, :restricted, project: project,
      versions: build_list(:ai_catalog_software_factory_version, 1, :released, item: nil, version: '1.0.0',
        definition: definition))
    create(:ai_catalog_item_consumer, project: project, item: item)
  end

  describe '#to_h' do
    context 'without an enabled Software Factory' do
      it 'is empty when the project has no file' do
        expect(statuses.to_h).to eq({})
      end

      context 'with a file' do
        let(:file_content) do
          { 'status' => { 'review' => 'Done', 'triage' => 'To do', 'plan' => 'In progress',
                          'build' => 'In progress', 'complete' => 'Done' } }.to_yaml
        end

        it 'returns the status of each stage that is not skipped, in stage order' do
          expect(statuses.to_h).to eq(
            { 'triage' => 'To do', 'plan' => 'In progress', 'build' => 'In progress', 'review' => 'Done' })
          expect(statuses.to_h.keys).to eq(%w[triage plan build review])
        end

        it 'leaves out the keys that are not stages' do
          expect(statuses.to_h.keys).not_to include('complete', 'declined', 'blocked', 'by_work_item_type')
        end

        it 'reads the file once' do
          expect(Ai::DapFactory::ConfigurationFile).to receive(:new).once.and_call_original

          2.times { statuses.to_h }
        end
      end

      context 'with an invalid file' do
        let(:file_content) { { 'status' => { 'triage' => 'No such status' } }.to_yaml }

        it 'is empty, and logs nothing' do
          expect(Gitlab::AppJsonLogger).not_to receive(:warn)

          expect(statuses.to_h).to eq({})
        end
      end
    end

    context 'with an enabled Software Factory' do
      let(:file_content) { { 'status' => { 'triage' => 'Done' } }.to_yaml }
      let(:definition_status) do
        { 'triage' => 'to do', 'plan' => 'In progress', 'build' => 'Done', 'plan_approved' => 'Plan approved' }
      end

      let(:stages) do
        stage_settings('triage' => {}, 'plan' => {}, 'build' => { 'enabled' => false }, 'ship' => {})
      end

      before do
        create_version(definition_status: definition_status, stages: stages)
      end

      it 'returns the enabled stages that have a status, in stage order, not reading the file' do
        expect(Ai::DapFactory::ConfigurationFile).not_to receive(:new)

        expect(statuses.to_h.keys).to eq(%w[triage plan])
      end

      it 'spells the status as the project spells it' do
        expect(statuses.to_h).to eq({ 'triage' => 'To do', 'plan' => 'In progress' })
      end

      it 'leaves out plan_approved, and an enabled stage without a status' do
        expect(statuses.to_h.keys).not_to include('plan_approved', 'ship')
      end

      it 'looks up only the asked stage in the project for #status' do
        expect(WorkItems::Statuses::Finder).to receive(:new).once.and_call_original

        expect(statuses.status('triage')).to eq('To do')
      end

      context 'when the version cannot be read' do
        before do
          Ai::Catalog::ItemConsumer.last.update_column(:pinned_version_prefix, '9.9.9')
          allow(Gitlab::ErrorTracking).to receive(:track_and_raise_for_dev_exception)
        end

        it 'is empty without reading the file, and logs a warning', :aggregate_failures do
          expect(Ai::DapFactory::ConfigurationFile).not_to receive(:new)
          expect(Gitlab::AppJsonLogger).to receive(:warn)
            .with(hash_including(
              Labkit::Fields::GL_PROJECT_ID => project.id,
              Labkit::Fields::ADDITIONAL_DETAILS => a_kind_of(String))).once

          expect(statuses.to_h).to eq({})
          statuses.to_h
        end
      end

      context 'when a status was renamed after the setup' do
        let(:definition_status) { { 'triage' => 'Renamed status' } }
        let(:stages) { stage_settings('triage' => {}) }

        it 'keeps the old name, so no status of the project matches it' do
          expect(statuses.to_h).to eq({ 'triage' => 'Renamed status' })
        end
      end
    end
  end
end
