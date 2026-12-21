# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Import::AfterExportStrategies::CustomTemplateExportImportStrategy, feature_category: :importers do
  using RSpec::Parameterized::TableSyntax

  subject(:strategy) { described_class.new(export_into_project_id: project.id) }

  def failure_message(reason)
    format(_('Failed to create project from template: %{reason}'), reason: reason)
  end

  describe 'validations' do
    it 'export_into_project_id must be present' do
      expect(described_class.new(export_into_project_id: nil)).to be_invalid
      expect(described_class.new(export_into_project_id: 1)).to be_valid
    end
  end

  describe '#execute' do
    before do
      allow_next_instance_of(ProjectExportWorker) do |job|
        allow(job).to receive(:jid).and_return(SecureRandom.hex(8))
      end

      stub_licensed_features(custom_project_templates: true)
      allow(RepositoryImportWorker).to receive(:new).and_return(repository_import_worker)
      allow(repository_import_worker).to receive(:perform)
    end

    let!(:project_template) { create(:project, :small_repo, :with_export, creator: user) }
    let(:project) { create(:project, :import_scheduled, creator: user, import_type: 'gitlab_custom_project_template') }
    let(:user) { build(:user) }
    let(:repository_import_worker) { RepositoryImportWorker.new }

    it 'updates the project import_source with the path to import' do
      strategy.execute(user, project_template)

      expect(project.reload.import_export_upload_by_user(user).import_file.file).not_to be_nil
    end

    it 'imports repository' do
      expect(repository_import_worker).to receive(:perform).with(project.id).and_call_original

      strategy.execute(user, project_template)

      expect(project_template.repository.ls_files('HEAD')).to eq project.repository.ls_files('HEAD')
    end

    it 'removes the exported project file after the import' do
      expect(project_template).to receive(:remove_export_for_user).with(user)

      strategy.execute(user, project_template)
    end

    describe 'export_file' do
      let(:project_template) { create(:project, :with_export, creator: user) }

      before do
        allow(strategy).to receive(:project).and_return(project_template)
      end

      it 'returns the path from object storage' do
        strategy.execute(user, project_template)

        expect(strategy.send(:export_file)).not_to be_nil
      end
    end

    context 'when we fail to transfer the upload to the new project' do
      before do
        dummy_upload = ImportExportUpload.new.tap do |upload|
          allow(upload).to receive(:save!) do
            upload.errors.add(:base, 'something wrong with file')
            raise ActiveRecord::RecordInvalid, upload
          end
        end
        allow(ImportExportUpload).to receive(:new).and_return(dummy_upload)
      end

      it 'logs the error to the shared object' do
        strategy.execute(user, project_template)

        expect(project_template.import_export_shared.errors)
          .to include('Validation failed: something wrong with file')

        expect(project.reload.import_state.status).to eq('failed')
        expect(project.import_state.last_error).to eq('something wrong with file')
      end
    end

    context 'when the template export file is missing' do
      shared_examples 'a failed template import' do
        it 'fails the destination project with a readable error', :aggregate_failures do
          strategy.execute(user, project_template)

          expect(project.reload.import_state).to be_failed
          expect(project.import_state.last_error)
            .to eq(failure_message(_('The template export file is missing')))
        end

        it 'records the specific error and does not import the repository', :aggregate_failures do
          expect(repository_import_worker).not_to receive(:perform)

          expect(strategy.execute(user, project_template)).to be(false)

          expect(project_template.import_export_shared.errors)
            .to contain_exactly(_('The template export file is missing'))
        end
      end

      context 'when there is no export file' do
        before do
          allow(strategy).to receive(:export_file).and_return(nil)
        end

        it_behaves_like 'a failed template import'
      end

      context 'when the export file does not exist in storage' do
        before do
          allow(strategy).to receive(:export_file)
            .and_return(instance_double(CarrierWave::SanitizedFile, exists?: false))
        end

        it_behaves_like 'a failed template import'
      end

      context 'when checking the export file in object storage raises' do
        let(:excon_error) { Excon::Error::Socket.new(StandardError.new('https://storage.example.com/secret-bucket')) }

        before do
          allow(strategy).to receive(:export_file).and_return(instance_double(CarrierWave::Storage::Fog::File))
          allow(strategy.send(:export_file)).to receive(:exists?).and_raise(excon_error)
        end

        it 'fails the destination project without leaking the storage error', :aggregate_failures do
          allow(::Gitlab::ErrorTracking).to receive(:track_exception).and_call_original

          strategy.execute(user, project_template)

          expect(::Gitlab::ErrorTracking).to have_received(:track_exception).with(excon_error, project_id: project.id)
          expect(project.reload.import_state).to be_failed
          expect(project.import_state.last_error)
            .to eq(failure_message(_('The template export file is missing')))
        end
      end
    end

    context 'when reading the template export from object storage raises' do
      it 'fails the destination project without leaking the storage error' do
        allow(strategy).to receive(:prepare_template_environment)
          .and_raise(Excon::Error::Socket.new(StandardError.new('bucket.storage.example.com')))

        strategy.execute(user, project_template)

        expect(project.reload.import_state.last_error)
          .to eq(failure_message(_('The template export could not be read from storage')))
      end
    end

    context 'when the strategy fails with an error that is not safe to show' do
      let(:generic_error) { failure_message(_('An unexpected error occurred')) }

      where(:error_class, :message) do
        StandardError                  | 'PG::UndefinedTable bucket.s3.internal host=db01'
        ActiveRecord::StatementInvalid | 'PG::UndefinedTable: ERROR: relation "secrets" does not exist'
        Fog::Errors::Error             | 'bucket.s3.internal host=db01'
        SocketError                    | 'getaddrinfo: Name or service not known (db01.internal)'
      end

      with_them do
        it 'reports an unexpected error and leaves the details to error tracking', :aggregate_failures do
          error = error_class.new(message)
          allow(strategy).to receive(:prepare_template_environment).and_raise(error)
          allow(::Gitlab::ErrorTracking).to receive(:track_exception).and_call_original

          expect(strategy.execute(user, project_template)).to be(false)

          expect(::Gitlab::ErrorTracking).to have_received(:track_exception).with(error, anything)
          expect(project.reload.import_state).to be_failed
          expect(project.import_state.last_error).to eq(generic_error)
          expect(project.import_state.last_error).not_to include(message)
        end
      end

      it 'reports an unexpected error for an object storage client error', :aggregate_failures do
        error = Aws::S3::Errors::AccessDenied.new(nil, 'bucket.s3.internal')
        allow(strategy).to receive(:prepare_template_environment).and_raise(error)

        strategy.execute(user, project_template)

        expect(project.reload.import_state.last_error).to eq(generic_error)
        expect(project.import_state.last_error).not_to include('bucket.s3.internal')
      end
    end

    context 'when the export is not ready' do
      before do
        allow(strategy).to receive(:sleep)
        allow(project_template).to receive(:export_file_exists?).and_return(false)
      end

      it 'fails the destination project and re-raises the error' do
        expect { strategy.execute(user, project_template) }
          .to raise_error(described_class::ExportNotReadyError)

        aggregate_failures do
          expect(project.reload.import_state).to be_failed
          expect(project.import_state.last_error)
            .to eq(failure_message(_('The template export was not ready in time')))
        end
      end
    end

    context 'when the destination project cannot be failed anymore' do
      before do
        allow(strategy).to receive(:export_file).and_return(nil)
      end

      it 'does not change an import that already finished' do
        project.import_state.update!(status: 'finished')

        expect { strategy.execute(user, project_template) }.not_to change { project.import_state.reload.attributes }
      end

      it 'does not overwrite the error of an import that already failed' do
        project.import_state.update!(status: 'failed', last_error: 'original error')

        expect { strategy.execute(user, project_template) }.not_to change { project.import_state.reload.attributes }
      end

      it 'does not overwrite an error recorded by a better source', :aggregate_failures do
        project.import_state.update!(last_error: 'original error')

        strategy.execute(user, project_template)

        expect(project.import_state.reload.last_error).to eq('original error')
        expect(project.import_state).to be_scheduled
      end

      it 'does not mask the original error when failing the destination raises', :aggregate_failures do
        allow(::Project).to receive(:find_by_id).and_raise(ActiveRecord::ConnectionNotEstablished)
        allow(::Gitlab::ErrorTracking).to receive(:track_exception).and_call_original

        expect(strategy.execute(user, project_template)).to be(false)
        expect(::Gitlab::ErrorTracking).to have_received(:track_exception)
          .with(an_instance_of(ActiveRecord::ConnectionNotEstablished), project_id: project.id)
        expect(project_template.import_export_shared.errors)
          .to contain_exactly(_('The template export file is missing'))
      end
    end
  end
end
