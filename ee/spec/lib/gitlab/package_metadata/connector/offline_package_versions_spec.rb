# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::PackageMetadata::Connector::OfflinePackageVersions, feature_category: :software_composition_analysis do
  include_context 'with a fake package versions PDS'

  let(:base_uri) { Dir.mktmpdir }
  let(:sync_config) { PackageMetadata::SyncConfiguration.new('package_versions', :offline, base_uri, 'v3', 'npm') }
  let(:connector) { described_class.new(sync_config) }
  let(:full_dataset_dir) { File.join(base_uri, 'v3', 'npm', 'full_dataset') }

  after do
    FileUtils.rm_rf(base_uri)
  end

  def write_year(year, checkpoint:, shards:)
    dir = File.join(full_dataset_dir, year.to_s)
    FileUtils.mkdir_p(dir)
    shards.each { |name, lines| File.binwrite(File.join(dir, name), tar_zst([lines])) }
    File.write(File.join(dir, 'checkpoint.json'), checkpoint) if checkpoint
  end

  describe '#snapshot_years' do
    subject(:response) { connector.snapshot_years(start_year: 2025, end_year: 2025) }

    context 'when the year has a checkpoint and every shard' do
      before do
        write_year(2025, checkpoint: { until: 1_764_000_000, shards: 2 }.to_json,
          shards: { '00.tar.zst' => [], '01.tar.zst' => [] })
      end

      it 'lists the year with its cutoff and local shard paths', :aggregate_failures do
        expect(response.status).to eq(:ok)
        expect(response.years.size).to eq(1)

        snapshot = response.years.first
        expect(snapshot).to have_attributes(year: 2025, snapshot_until: 1_764_000_000, listed_shard_count: 2)
        expect(snapshot).to be_complete
        expect(snapshot.shards.map(&:index)).to eq([0, 1])
        expect(snapshot.shards.first.url).to eq(File.join(full_dataset_dir, '2025', '00.tar.zst'))
      end
    end

    context 'when a shard in the middle is missing' do
      before do
        write_year(2025, checkpoint: { until: 1_764_000_000, shards: 3 }.to_json,
          shards: { '00.tar.zst' => [], '02.tar.zst' => [] })
      end

      it 'lists the shards it has and reports the year incomplete', :aggregate_failures do
        snapshot = response.years.first

        expect(snapshot.shards.map(&:index)).to eq([0, 2])
        expect(snapshot.listed_shard_count).to eq(3)
        expect(snapshot).not_to be_complete
      end
    end

    context 'when the last shard is missing' do
      before do
        write_year(2025, checkpoint: { until: 1_764_000_000, shards: 3 }.to_json,
          shards: { '00.tar.zst' => [], '01.tar.zst' => [] })
      end

      it 'reports the year incomplete', :aggregate_failures do
        snapshot = response.years.first

        expect(snapshot.shards.map(&:index)).to eq([0, 1])
        expect(snapshot).not_to be_complete
      end
    end

    context 'when the folder holds files that are not shards of this snapshot' do
      before do
        write_year(2025, checkpoint: { until: 1_764_000_000, shards: 1 }.to_json,
          shards: { '00.tar.zst' => [], '01.tar.zst' => [], 'notes.tar.zst' => [] })
      end

      it 'ignores names that are not hexadecimal and shards past the checkpoint count', :aggregate_failures do
        snapshot = response.years.first

        expect(snapshot.shards.map(&:index)).to eq([0])
        expect(snapshot).to be_complete
      end
    end

    context 'when the year folder does not exist' do
      it 'answers that the year is not published', :aggregate_failures do
        expect(response.status).to eq(:year_not_published)
        expect(response.years).to be_empty
      end
    end

    where(:checkpoint) do
      [
        [nil],
        ['not json'],
        [[1].to_json],
        [{ until: '1764000000', shards: 2 }.to_json],
        [{ until: 1_764_000_000 }.to_json],
        [{ until: 1_764_000_000, shards: 0 }.to_json],
        [{ until: 0, shards: 2 }.to_json]
      ]
    end

    with_them do
      before do
        write_year(2025, checkpoint: checkpoint, shards: { '00.tar.zst' => [] })
      end

      it 'treats a year without a valid checkpoint as not published' do
        expect(response.status).to eq(:year_not_published)
      end
    end

    context 'when the range covers several years' do
      subject(:response) { connector.snapshot_years(start_year: 2024, end_year: 2026) }

      before do
        write_year(2024, checkpoint: { until: 1_764_000_000, shards: 1 }.to_json, shards: { '00.tar.zst' => [] })
        write_year(2026, checkpoint: { until: 1_764_000_000, shards: 1 }.to_json, shards: { '00.tar.zst' => [] })
      end

      it 'lists each year that has a checkpoint, oldest first' do
        expect(response.years.map(&:year)).to eq([2024, 2026])
      end
    end
  end

  describe '#shard_files' do
    subject(:files) { connector.shard_files(shard, snapshot_until: 1_764_000_000) }

    let(:line) { version_line('left-pad', '1.0.0', 1_740_000_000) }
    let(:shard) do
      Gitlab::PackageMetadata::Connector::PackageVersionsPds::Shard.new(index: 10,
        url: File.join(full_dataset_dir, '2025', '0a.tar.zst'))
    end

    before do
      write_year(2025, checkpoint: { until: 1_764_000_000, shards: 11 }.to_json, shards: { '0a.tar.zst' => [line] })
    end

    it 'reads the local archive as snapshot files of the shard', :aggregate_failures do
      expect(files.size).to eq(1)
      expect(files.first).to have_attributes(sequence: 1_764_000_000, chunk: 10)
      expect(files.first).to be_snapshot
      expect(files.first.to_a).to eq([{ 'name' => 'left-pad', 'version' => '1.0.0', 'release_date' => '1740000000' }])
    end

    context 'when the archive cannot be decompressed' do
      before do
        File.binwrite(shard.url, 'not-a-valid-zstd-archive')
      end

      it 'raises an unreadable shard error naming the file' do
        expect { files }.to raise_error(described_class::UnreadableShardError, /0a\.tar\.zst/)
      end
    end

    context 'when the archive decompresses but is not a tar archive' do
      before do
        File.binwrite(shard.url, Zstd.compress('not a tar archive' * 50))
      end

      it 'raises an unreadable shard error naming the file' do
        expect { files }.to raise_error(described_class::UnreadableShardError, /0a\.tar\.zst/)
      end
    end

    context 'when the archive is gone' do
      before do
        File.delete(shard.url)
      end

      it 'raises an unreadable shard error naming the file' do
        expect { files }.to raise_error(described_class::UnreadableShardError, /0a\.tar\.zst/)
      end
    end
  end
end
