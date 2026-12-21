# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Packages::CleanupPackageFilesService, feature_category: :package_registry do
  let_it_be(:package) { create(:generic_package) }
  let_it_be(:other_file) { create(:package_file, package: package) }

  let(:service) { described_class.new }

  subject(:execute) { service.execute }

  def stub_remove
    allow_next_instances_of(Packages::PackageFileUploader, nil) do |uploader|
      allow(uploader).to receive(:remove!).and_wrap_original do |original|
        yield(uploader.model, original)
      end
    end
  end

  context 'without package files pending destruction' do
    it 'returns an empty payload' do
      expect(execute.payload).to eq(destroyed_ids: [], error_count: 0)
    end
  end

  context 'with package files pending destruction' do
    let_it_be(:package_files) { create_list(:package_file, 2, :pending_destruction, package: package) }

    it 'removes the objects and deletes the rows', :aggregate_failures do
      fresh_file = create(:package_file, :pending_destruction, package: package)
      path = fresh_file.file.path

      expect { execute }.to change { File.exist?(path) }.from(true).to(false)
        .and change { Packages::PackageFile.count }.by(-3)

      expect(other_file.reload).to be_default
    end

    it 'returns the destroyed ids' do
      expect(execute.payload).to match(destroyed_ids: match_array(package_files.map(&:id)), error_count: 0)
    end

    def pending_packages_size(project)
      project.statistics.counter(:packages_size).get
    end

    it 'decreases the project packages size', :clean_gitlab_redis_shared_state do
      expect { execute }.to change { pending_packages_size(package.project) }.by(-package_files.sum(&:size))
    end

    context 'with files from two projects' do
      let_it_be(:other_project_file) { create(:package_file, :pending_destruction) }

      it 'decreases the packages size of each project', :clean_gitlab_redis_shared_state do
        expect { execute }
          .to change { pending_packages_size(package.project) }.by(-package_files.sum(&:size))
          .and change { pending_packages_size(other_project_file.project) }.by(-other_project_file.size)
      end

      context 'when the project of a file is gone' do
        before do
          allow_next_found_instances_of(Packages::PackageFile, 3) do |package_file|
            allow(package_file).to receive(:project).and_wrap_original do |original|
              original.call unless package_file.id == other_project_file.id
            end
          end
        end

        it 'updates the statistics of the other project only', :clean_gitlab_redis_shared_state do
          expect(Gitlab::ErrorTracking).not_to receive(:log_exception)

          expect { execute }
            .to change { pending_packages_size(package.project) }.by(-package_files.sum(&:size))
            .and not_change { pending_packages_size(other_project_file.project) }
        end
      end
    end

    context 'with a file of size zero' do
      let_it_be(:empty_file) { create(:package_file, :pending_destruction, size: 0) }

      it 'destroys the file without a statistics update for its project', :aggregate_failures do
        expect(ProjectStatistics).to receive(:bulk_increment_statistic)
          .with(package.project, :packages_size, anything).and_call_original
        expect(ProjectStatistics).not_to receive(:bulk_increment_statistic).with(empty_file.project, any_args)

        expect { execute }.to change { Packages::PackageFile.count }.by(-3)
      end
    end

    context 'with more files than the batch size' do
      before do
        stub_const("#{described_class}::BATCH_SIZE", 1)
      end

      it 'destroys the file with the lowest id first', :aggregate_failures do
        expect { execute }.to change { Packages::PackageFile.count }.by(-1)

        expect(Packages::PackageFile.find_by(id: package_files.first.id)).to be_nil
        expect(package_files.last.reload).to be_pending_destruction
      end
    end

    context 'when an object removal fails' do
      before do
        stub_remove do |model, original|
          raise 'Error!' if model.id == package_files.first.id

          original.call
        end
      end

      it 'sets the file to error and destroys the others', :aggregate_failures do
        expect(Gitlab::ErrorTracking).to receive(:log_exception)
          .with(instance_of(RuntimeError), class: described_class.name, package_file_id: package_files.first.id)

        expect(execute.payload).to eq(destroyed_ids: [package_files.last.id], error_count: 1)

        expect(package_files.first.reload).to be_error
        expect(Packages::PackageFile.find_by(id: package_files.last.id)).to be_nil
      end
    end

    context 'when the deadline passes during the batch' do
      before do
        allow_next_instance_of(Gitlab::Metrics::RuntimeLimiter) do |runtime_limiter|
          allow(runtime_limiter).to receive(:over_time?).and_return(false, true)
        end
      end

      it 'destroys the files removed so far and releases the others', :aggregate_failures do
        expect { execute }.to change { Packages::PackageFile.count }.by(-1)

        expect(Packages::PackageFile.id_in(package_files.map(&:id))).to all(be_pending_destruction)
      end
    end

    context 'when the deadline has passed before the first removal' do
      before do
        stub_const("#{described_class}::MAX_RUNTIME", -1.second)
      end

      it 'releases the claimed files without removing them', :aggregate_failures do
        stub_remove { raise 'remove! must not be called' }

        expect { execute }.not_to change { Packages::PackageFile.count }

        expect(package_files.map(&:reload)).to all(be_pending_destruction)
      end
    end

    context 'when the row deletion fails' do
      before do
        allow(Packages::PackageFile.connection).to receive(:delete).and_raise(ActiveRecord::QueryCanceled)
      end

      it 'releases the files for a retry and raises', :aggregate_failures do
        expect { execute }.to raise_error(ActiveRecord::QueryCanceled)

        expect(package_files.map(&:reload)).to all(be_pending_destruction)
      end
    end

    context 'when the release update fails' do
      before do
        allow(Packages::PackageFile.connection).to receive(:delete).and_raise(ActiveRecord::QueryCanceled)
        allow(Packages::PackageFile).to receive(:processing).and_raise(ActiveRecord::StatementInvalid)
      end

      it 'tracks the failed release and does not mask the original error', :aggregate_failures do
        expect(Gitlab::ErrorTracking).to receive(:track_exception)
          .with(instance_of(ActiveRecord::StatementInvalid), class: described_class.name,
            claimed_package_file_ids: array_including(package_files.map(&:id)))

        expect { execute }.to raise_error(ActiveRecord::QueryCanceled)

        expect(package_files.map(&:reload)).to all(be_processing)
      end
    end

    context 'when Sidekiq shuts down during the batch' do
      before do
        stub_remove { raise Sidekiq::Shutdown }
      end

      it 'releases the claimed files and re-raises', :aggregate_failures do
        expect { execute }.to raise_error(Sidekiq::Shutdown)

        expect(package_files.map(&:reload)).to all(be_pending_destruction)
      end
    end

    context 'when the claim fails' do
      before do
        allow(Packages::PackageFile).to receive(:claim_pending_destruction_ids).and_raise(ActiveRecord::QueryCanceled)
      end

      it 'raises' do
        expect { execute }.to raise_error(ActiveRecord::QueryCanceled)
      end
    end
  end

  context 'with Conan package files' do
    let_it_be(:conan_package) { create(:conan_package, without_package_files: true) }
    let_it_be(:remaining_file) { create(:conan_package_file, :conan_recipe_file, package: conan_package) }

    it 'destroys a file without metadata', :aggregate_failures do
      create(:conan_package_file, :conan_recipe_file, :pending_destruction, package: conan_package,
        without_loaded_metadatum: true)

      expect(Gitlab::ErrorTracking).not_to receive(:log_exception)

      expect { execute }.to change { Packages::PackageFile.count }.by(-1)
    end

    it 'destroys a file whose metadata has no revisions', :aggregate_failures do
      file = create(:conan_package_file, :conan_recipe_file, :pending_destruction, package: conan_package,
        without_loaded_metadatum: true)
      create(:conan_file_metadatum, :recipe_file, package_file: file)

      expect(Gitlab::ErrorTracking).not_to receive(:log_exception)

      expect { execute }.to change { Packages::PackageFile.count }.by(-1)
        .and not_change { Packages::Conan::RecipeRevision.count }
    end
  end

  context 'when the last package files of two packages are destroyed' do
    let_it_be(:package_files) { create_list(:package_file, 2, :pending_destruction) }

    it 'destroys both packages' do
      expect { execute }.to change { Packages::Package.count }.by(-2)
    end

    context 'when the statistics update fails for one project' do
      let(:failing_project) { package_files.first.project }
      let(:other_project) { package_files.last.project }

      before do
        allow(ProjectStatistics).to receive(:bulk_increment_statistic).and_call_original
        allow(ProjectStatistics).to receive(:bulk_increment_statistic)
          .with(failing_project, any_args).and_raise('Error!')
      end

      it 'logs the error, updates the other project and still destroys the packages', :aggregate_failures do
        expect(Gitlab::ErrorTracking).to receive(:log_exception)
          .with(instance_of(RuntimeError), class: described_class.name, project_id: failing_project.id)
        expect(ProjectStatistics).to receive(:bulk_increment_statistic).with(other_project, any_args).and_call_original

        expect { execute }.to change { Packages::Package.count }.by(-2)
      end
    end

    context 'when destroying one package fails' do
      before do
        allow_next_found_instances_of(Packages::Package, 2) do |found_package|
          allow(found_package).to receive(:destroy).and_wrap_original do |original|
            raise 'Error!' if found_package.id == package_files.first.package_id

            original.call
          end
        end
      end

      it 'logs the error and destroys the other package', :aggregate_failures do
        expect(Gitlab::ErrorTracking).to receive(:log_exception)
          .with(instance_of(RuntimeError), class: described_class.name, package_id: package_files.first.package_id)

        expect { execute }.to change { Packages::Package.count }.by(-1)

        expect(Packages::Package.find_by(id: package_files.last.package_id)).to be_nil
      end
    end
  end
end
