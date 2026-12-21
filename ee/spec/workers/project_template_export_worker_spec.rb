# frozen_string_literal: true

require 'spec_helper'

RSpec.describe ProjectTemplateExportWorker, feature_category: :groups_and_projects do
  it_behaves_like 'export worker'

  describe '#perform when the export fails' do
    subject(:worker) { described_class.new }

    def failure_message(reason)
      format(_('Failed to create project from template: %{reason}'), reason: reason)
    end

    let_it_be(:user) { create(:user) }
    let_it_be(:template) { create(:project) }

    let_it_be_with_reload(:destination) do
      create(:project, :import_scheduled, import_type: 'gitlab_custom_project_template')
    end

    let(:strategy) do
      {
        'klass' => 'Import::AfterExportStrategies::CustomTemplateExportImportStrategy',
        'export_into_project_id' => destination.id
      }
    end

    before do
      allow_next_instance_of(described_class) do |job|
        allow(job).to receive(:jid).and_return(SecureRandom.hex(8))
      end

      allow_next_instance_of(::Projects::ImportExport::ExportService) do |service|
        allow(service).to receive(:execute).and_raise(StandardError, 'export failed')
      end
    end

    it 'fails the destination project and re-raises the error' do
      expect { worker.perform(user.id, template.id, strategy, {}) }.to raise_error(StandardError, 'export failed')

      aggregate_failures do
        expect(destination.reload.import_state).to be_failed
        expect(destination.import_state.last_error)
          .to eq(failure_message(_('An unexpected error occurred')))
      end
    end

    it 'does not overwrite an existing error' do
      destination.import_state.update!(last_error: 'original error')

      expect { worker.perform(user.id, template.id, strategy, {}) }.to raise_error(StandardError, 'export failed')

      aggregate_failures do
        expect(destination.reload.import_state.last_error).to eq('original error')
        expect(destination.import_state).to be_scheduled
      end
    end

    it 'does not show the details of the error to users' do
      message = 'PG::UndefinedTable bucket.s3.internal host=db01'
      allow_next_instance_of(::Projects::ImportExport::ExportService) do |service|
        allow(service).to receive(:execute).and_raise(ActiveRecord::StatementInvalid, message)
      end

      expect { worker.perform(user.id, template.id, strategy, {}) }
        .to raise_error(ActiveRecord::StatementInvalid, message)

      aggregate_failures do
        expect(destination.reload.import_state.last_error)
          .to eq(failure_message(_('An unexpected error occurred')))
        expect(destination.import_state.last_error).not_to include('db01')
      end
    end

    it 're-raises the original error when failing the destination raises' do
      allow(::Project).to receive(:find_by_id).and_call_original
      allow(::Project).to receive(:find_by_id).with(destination.id).and_raise(ActiveRecord::ConnectionNotEstablished)

      expect { worker.perform(user.id, template.id, strategy, {}) }.to raise_error(StandardError, 'export failed')
    end

    it 'only re-raises the error when the strategy has no destination project id' do
      strategy['export_into_project_id'] = nil

      expect { worker.perform(user.id, template.id, strategy, {}) }
        .to raise_error(StandardError, 'export failed')

      expect(destination.reload.import_state).to be_scheduled
    end

    it 'only re-raises the error when no strategy is given' do
      expect { worker.perform(user.id, template.id, nil, {}) }
        .to raise_error(StandardError, 'export failed')

      expect(destination.reload.import_state).to be_scheduled
    end

    it 'only re-raises the error when the destination project does not exist' do
      strategy['export_into_project_id'] = non_existing_record_id

      expect { worker.perform(user.id, template.id, strategy, {}) }
        .to raise_error(StandardError, 'export failed')

      expect(destination.reload.import_state).to be_scheduled
    end
  end
end
