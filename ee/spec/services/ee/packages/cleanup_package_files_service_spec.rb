# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Packages::CleanupPackageFilesService, feature_category: :package_registry do
  let_it_be(:package) { create(:generic_package) }
  let_it_be(:package_files) { create_list(:package_file, 2, :pending_destruction, package: package) }

  subject(:execute) { described_class.new.execute }

  before do
    allow(::Geo::EventStore).to receive(:can_create_event?).and_return(true)
  end

  it 'publishes Geo deleted events for the destroyed package files' do
    expected_params = package_files.map do |package_file|
      hash_including(model_record_id: package_file.id, blob_path: package_file.file.relative_path)
    end

    expect(::Geo::PackageFileReplicator).to receive(:bulk_create_delete_events_async)
      .with(match_array(expected_params))

    execute
  end

  context 'when an object removal fails' do
    before do
      allow_next_instances_of(Packages::PackageFileUploader, nil) do |uploader|
        allow(uploader).to receive(:remove!).and_wrap_original do |original|
          raise 'Error!' if uploader.model.id == package_files.first.id

          original.call
        end
      end
    end

    it 'publishes a Geo deleted event only for the destroyed package file' do
      expect(::Geo::PackageFileReplicator).to receive(:bulk_create_delete_events_async)
        .with([hash_including(model_record_id: package_files.last.id)])

      execute
    end
  end

  context 'when the Geo params of one package file cannot be built' do
    before do
      allow_next_instances_of(::Geo::PackageFileReplicator, nil) do |replicator|
        allow(replicator).to receive(:deleted_params).and_wrap_original do |original|
          raise 'Error!' if replicator.model_record_id == package_files.first.id

          original.call
        end
      end
    end

    it 'destroys both files and publishes the event of the other one', :aggregate_failures do
      expect(Gitlab::ErrorTracking).to receive(:log_exception)
        .with(instance_of(RuntimeError), class: described_class.name, package_file_id: package_files.first.id)
      expect(::Geo::PackageFileReplicator).to receive(:bulk_create_delete_events_async)
        .with([hash_including(model_record_id: package_files.last.id)])

      expect { execute }.to change { Packages::PackageFile.count }.by(-2)
    end
  end

  context 'when publishing the Geo events fails' do
    before do
      allow(::Geo::PackageFileReplicator).to receive(:bulk_create_delete_events_async).and_raise('Error!')
    end

    it 'logs the error and returns the destroyed files', :aggregate_failures do
      expect(Gitlab::ErrorTracking).to receive(:log_exception)
        .with(instance_of(RuntimeError), class: described_class.name)

      expect(execute).to be_success
      expect(execute.payload[:destroyed_ids]).to match_array(package_files.map(&:id))
      expect(Packages::PackageFile.id_in(package_files.map(&:id))).to be_empty
    end
  end

  context 'when a later cleanup step raises after the rows are deleted' do
    before do
      allow(ProjectStatistics).to receive(:bulk_increment_statistic).and_raise(Sidekiq::Shutdown)
    end

    it 'publishes the Geo deleted events before the raise', :aggregate_failures do
      expect(::Geo::PackageFileReplicator).to receive(:bulk_create_delete_events_async)
        .with(match_array(package_files.map { |package_file| hash_including(model_record_id: package_file.id) }))

      expect { execute }.to raise_error(Sidekiq::Shutdown)
      expect(Packages::PackageFile.id_in(package_files.map(&:id))).to be_empty
    end
  end

  context 'when no Geo event can be created' do
    before do
      allow(::Geo::EventStore).to receive(:can_create_event?).and_return(false)
    end

    it 'destroys the files without building Geo events', :aggregate_failures do
      expect(::Geo::PackageFileReplicator).not_to receive(:bulk_create_delete_events_async)

      expect { execute }.to change { Packages::PackageFile.count }.by(-2)
    end
  end

  context 'when package file replication is disabled' do
    before do
      stub_feature_flags(geo_package_file_replication: false)
    end

    it 'does not publish Geo deleted events' do
      expect(::Geo::PackageFileReplicator).not_to receive(:bulk_create_delete_events_async)

      execute
    end
  end
end
