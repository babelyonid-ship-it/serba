# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::Cleanup::RemoteLfsObjects, feature_category: :source_code_management do
  include_examples 'remote object storage cleaner' do
    let(:bucket_name) { 'lfs' }
    let(:model_class) { ::LfsObject }
    let(:stub_object_storage_uploader_for_cleaner) { stub_lfs_object_storage(direct_upload: true) }
    let(:model_with_file) { create(:lfs_object, :with_lfs_object_dot_iso_file) }
    let(:tracked_file_path) { model_with_file.file.path }
    let(:unknown_path_format_file_path) { 'foo/bar' }
    let(:untracked_valid_file_path) { "ab/cd/#{'0' * 60}" }
  end

  describe '#find_tracked_paths' do
    let(:cleaner) { described_class.new }
    let(:lfs_object) { create(:lfs_object, :with_lfs_object_dot_iso_file) }
    let(:tracked_path) { lfs_object.file.path }
    let(:untracked_path) { "ab/cd/#{'0' * 60}" }
    let(:unknown_format_path) { 'invalid/path/format' }

    subject(:tracked_paths) { cleaner.send(:find_tracked_paths, file_paths) }

    before do
      stub_lfs_object_storage(direct_upload: true)
    end

    context 'with a tracked file' do
      let(:file_paths) { [tracked_path] }

      it 'uses a tracked path in the bucket key format' do
        expect(tracked_path).to match(described_class::FILE_PATH_REGEXP)
      end

      it { is_expected.to contain_exactly(tracked_path) }
    end

    context 'with an untracked file' do
      let(:file_paths) { [untracked_path] }

      it { is_expected.to be_empty }
    end

    context 'with a path in an unknown format' do
      let(:file_paths) { [unknown_format_path] }

      it 'reports it as tracked so that an unrecognized layout is never deleted' do
        expect(tracked_paths).to contain_exactly(unknown_format_path)
      end

      it 'does not query the database' do
        queries = ActiveRecord::QueryRecorder.new { tracked_paths }

        expect(queries.log.grep(/FROM "lfs_objects"/)).to be_empty
      end
    end

    context 'with a mixed batch' do
      let(:other_lfs_object) { create(:lfs_object, :with_lfs_object_dot_iso_file, oid: 'a' * 64) }
      let(:file_paths) { [tracked_path, untracked_path, unknown_format_path, other_lfs_object.file.path] }

      it 'returns only the tracked and unrecognized paths' do
        expect(tracked_paths).to contain_exactly(tracked_path, other_lfs_object.file.path, unknown_format_path)
      end

      it 'resolves the batch with a single query' do
        file_paths

        queries = ActiveRecord::QueryRecorder.new { tracked_paths }

        expect(queries.log.grep(/FROM "lfs_objects"/).size).to eq(1)
      end
    end
  end

  describe '#expected_file_path_format_regexp' do
    let(:cleaner) { described_class.new }

    subject(:regexp) { cleaner.send(:expected_file_path_format_regexp) }

    it 'validates correct LFS object paths' do
      valid_path = "4e/07/#{'a' * 60}"

      expect(valid_path).to match(regexp)
    end

    it 'rejects invalid file paths', :aggregate_failures do
      invalid_path = 'invalid/path/format'
      short_path = "4e/07/#{'a' * 59}"

      expect(invalid_path).not_to match(regexp)
      expect(short_path).not_to match(regexp)
    end

    it 'rejects paths with extra segments to avoid data loss', :aggregate_failures do
      prefixed_path = "prefix/4e/07/#{'a' * 60}"
      suffixed_path = "4e/07/#{'a' * 60}/extra"

      expect(prefixed_path).not_to match(regexp)
      expect(suffixed_path).not_to match(regexp)
    end
  end

  describe '#run! grace period' do
    let(:logger) { Logger.new(nil) }
    let(:cleaner) { described_class.new(logger: logger) }
    let(:recent_file) do
      instance_double(Fog::AWS::Storage::File, key: "ab/cd/#{'1' * 60}", last_modified: 1.hour.ago)
    end

    let(:missing_timestamp_file) do
      instance_double(Fog::AWS::Storage::File, key: "ab/cd/#{'2' * 60}", last_modified: nil)
    end

    let(:old_file) do
      instance_double(Fog::AWS::Storage::File, key: "ab/cd/#{'3' * 60}", last_modified: 2.days.ago)
    end

    before do
      stub_lfs_object_storage
      remote_directory = Struct.new(:files).new(files: [recent_file, missing_timestamp_file, old_file])
      allow(cleaner).to receive(:remote_directory).and_return(remote_directory)
    end

    it 'retains recent or timestamp-less files when moving to lost_and_found' do
      expect(recent_file).not_to receive(:copy)
      expect(recent_file).not_to receive(:destroy)
      expect(missing_timestamp_file).not_to receive(:copy)
      expect(missing_timestamp_file).not_to receive(:destroy)
      expect(old_file).to receive(:copy)
      expect(old_file).to receive(:destroy)

      cleaner.run!(dry_run: false)
    end

    it 'retains recent or timestamp-less files when permanently deleting' do
      expect(recent_file).not_to receive(:destroy)
      expect(missing_timestamp_file).not_to receive(:destroy)
      expect(old_file).not_to receive(:copy)
      expect(old_file).to receive(:destroy)

      cleaner.run!(dry_run: false, delete: true)
    end

    it 'logs skipped recent and timestamp-less files in dry-run mode', :aggregate_failures do
      allow(logger).to receive(:info)
      allow(logger).to receive(:warn)

      cleaner.run!

      expect(logger).to have_received(:info).with(
        message: 'Skipping a file modified within the grace period',
        file_path: recent_file.key,
        last_modified: recent_file.last_modified
      )
      expect(logger).to have_received(:info).with(
        message: 'Skipping a file modified within the grace period',
        file_path: missing_timestamp_file.key,
        last_modified: nil
      )
    end
  end
end
