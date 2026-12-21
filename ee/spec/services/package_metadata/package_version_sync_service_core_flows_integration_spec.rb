# frozen_string_literal: true

require 'spec_helper'

# Core calendar-year sync flows end to end on real .tar.zst fixtures: a first sync of the years,
# resuming an interrupted year, applying deltas after the years, and replaying them after a late year.
RSpec.describe PackageMetadata::PackageVersionSyncService, :use_clean_rails_memory_store_caching,
  feature_category: :software_composition_analysis do
  include_context 'with a fake package versions PDS'

  let(:snapshot_until) { 1_764_000_000 }

  around do |example|
    travel_to(Time.utc(2026, 12, 1, 12)) { example.run }
  end

  before do
    allow(described_class).to receive(:start_year).and_return(2025)
  end

  def year_2025_shards
    [
      shard(0, version_line('a', '1.0.0', 1_740_000_000)),
      shard(1, version_line('b', '1.0.0', 1_740_000_000)),
      shard(2, version_line('c', '1.0.0', 1_740_000_000))
    ]
  end

  def year_2026_shards
    [shard(0, version_line('d', '1.0.0', 1_770_000_000))]
  end

  def run_sync_reading(shard_count)
    start = shard_reads.size
    allow(signal).to receive(:stop?) { shard_reads.size - start >= shard_count }

    described_class.execute(lease: lease)
  end

  def crash_once_before_writing(name)
    crashed = false
    allow(PackageMetadata::DataStore::PackageVersions).to receive(:upsert).and_wrap_original do |upsert, data|
      if !crashed && data.any? { |version| version.name == name }
        crashed = true
        raise ActiveRecord::QueryCanceled, "crash before writing #{name}"
      end

      upsert.call(data)
    end
  end

  shared_examples 'the calendar-year load flows' do
    it 'loads every year, writes each version with its date and creates the cursor at the cutoff',
      :aggregate_failures do
      run_sync

      expect(stored_dates).to eq(
        %w[a 1.0.0] => 1_740_000_000, %w[b 1.0.0] => 1_740_000_000, %w[c 1.0.0] => 1_740_000_000,
        %w[d 1.0.0] => 1_770_000_000
      )
      expect(year_states).to eq(2025 => 'done', 2026 => 'done')
      expect(PackageMetadata::SnapshotYear.find_by(year: 2025)).to have_attributes(chunk: 2,
        snapshot_until: snapshot_until)
      expect(cursor).to have_attributes(sequence: snapshot_until, chunk: 0, full_sync_target_sequence: nil)
    end

    it 'resumes a year stopped by the stop signal at the shard after the last committed one',
      :aggregate_failures do
      run_sync_reading(2)

      expect(year_states).to eq(2025 => 'loading', 2026 => 'done')
      expect(PackageMetadata::SnapshotYear.find_by(year: 2025).chunk).to eq(0)
      expect(stored_dates.keys).to eq([%w[a 1.0.0], %w[d 1.0.0]])

      run_sync

      expect(year_states).to eq(2025 => 'done', 2026 => 'done')
      expect(stored_dates.keys).to eq([%w[a 1.0.0], %w[b 1.0.0], %w[c 1.0.0], %w[d 1.0.0]])
      expect(shard_reads.size).to eq(4)
      expect(shard_reads).to eq(shard_reads.uniq)
    end

    it 'rolls back a shard that crashed between its two files and loads both files next run',
      :aggregate_failures do
      publish_year(year_entry(2025, snapshot_until, [
        shard(0, files: [[version_line('a', '1.0.0', 1_740_000_000)], [version_line('b', '1.0.0', 1_740_000_000)]]),
        shard(1, version_line('c', '1.0.0', 1_740_000_000))
      ]))
      crash_once_before_writing('b')

      expect { run_sync }.to raise_error(described_class::AllRegistriesFailedError)

      expect(PackageMetadata::SnapshotYear.find_by(year: 2025)).to have_attributes(state: 'loading', chunk: nil)
      expect(stored_dates.keys).to eq([%w[d 1.0.0]])

      run_sync

      expect(year_states).to eq(2025 => 'done', 2026 => 'done')
      expect(stored_dates.keys).to eq([%w[a 1.0.0], %w[b 1.0.0], %w[c 1.0.0], %w[d 1.0.0]])
    end

    it 'stops a year at a missing middle shard and continues it once the shard is supplied', :aggregate_failures do
      withhold_shard(2025, 1)
      run_sync

      expect(year_states).to eq(2025 => 'loading', 2026 => 'done')
      expect(PackageMetadata::SnapshotYear.find_by(year: 2025).chunk).to eq(0)
      expect(stored_dates.keys).to eq([%w[a 1.0.0], %w[d 1.0.0]])

      publish_shard(2025, 1)
      run_sync

      expect(year_states).to eq(2025 => 'done', 2026 => 'done')
      expect(stored_dates.keys).to eq([%w[a 1.0.0], %w[b 1.0.0], %w[c 1.0.0], %w[d 1.0.0]])
    end

    it 'does not finish a year whose last shard is missing until the shard is supplied', :aggregate_failures do
      withhold_shard(2025, 2)
      run_sync

      expect(year_states).to eq(2025 => 'loading', 2026 => 'done')
      expect(PackageMetadata::SnapshotYear.find_by(year: 2025).chunk).to eq(1)
      expect(stored_dates.keys).to eq([%w[a 1.0.0], %w[b 1.0.0], %w[d 1.0.0]])

      publish_shard(2025, 2)
      run_sync

      expect(year_states).to eq(2025 => 'done', 2026 => 'done')
      expect(stored_dates.keys).to eq([%w[a 1.0.0], %w[b 1.0.0], %w[c 1.0.0], %w[d 1.0.0]])
    end

    it 'continues a loading year after its loaded shards when a new cutoff keeps the shard count',
      :aggregate_failures do
      run_sync_reading(2)
      publish_year(year_entry(2025, snapshot_until + 3_600, [
        shard(0, version_line('a', '1.0.0', 1_740_000_100)),
        shard(1, version_line('b', '1.0.0', 1_740_000_100)),
        shard(2, version_line('c', '1.0.0', 1_740_000_100))
      ]))

      run_sync

      expect(PackageMetadata::SnapshotYear.find_by(year: 2025))
        .to have_attributes(state: 'done', snapshot_until: snapshot_until, shard_count: 3)
      expect(stored_dates).to include(%w[a 1.0.0] => 1_740_000_000, %w[b 1.0.0] => 1_740_000_100,
        %w[c 1.0.0] => 1_740_000_100)
      expect(cursor.sequence).to eq(snapshot_until)
    end

    it 'marks a year missing until it is published and due again, then loads it', :aggregate_failures do
      unpublish_year(2025)
      run_sync

      expect(year_states).to eq(2025 => 'missing', 2026 => 'done')
      expect(stored_dates.keys).to eq([%w[d 1.0.0]])

      publish_year(year_entry(2025, snapshot_until, year_2025_shards))
      travel 1.hour
      run_sync

      expect(year_states).to eq(2025 => 'missing', 2026 => 'done')

      travel 5.hours
      run_sync

      expect(year_states).to eq(2025 => 'done', 2026 => 'done')
      expect(stored_dates.keys).to eq([%w[a 1.0.0], %w[b 1.0.0], %w[c 1.0.0], %w[d 1.0.0]])
    end

    it 'finishes the loading year before a newer due year', :aggregate_failures do
      unpublish_year(2026)
      run_sync_reading(1)

      expect(year_states).to eq(2025 => 'loading', 2026 => 'missing')

      travel 6.hours
      publish_year(year_entry(2026, snapshot_until, year_2026_shards))
      run_sync_reading(2)

      expect(year_states).to eq(2025 => 'done', 2026 => 'missing')
      expect(stored_dates.keys).to eq([%w[a 1.0.0], %w[b 1.0.0], %w[c 1.0.0]])

      run_sync

      expect(year_states).to eq(2025 => 'done', 2026 => 'done')
    end
  end

  shared_examples 'the calendar-year delta flows' do
    it 'applies the deltas after the years, updating the stored dates and moving the cursor',
      :aggregate_failures do
      run_sync
      pds_deltas['npm'] = [
        { delta: snapshot_until + 100, lines: [version_line('a', '1.0.0', 1_740_000_100)] },
        { delta: snapshot_until + 200, lines: [version_line('a', '1.0.0', 1_740_000_200),
          version_line('e', '1.0.0', 1_770_000_200)] }
      ]

      run_sync

      expect(stored_dates).to include(%w[a 1.0.0] => 1_740_000_200, %w[e 1.0.0] => 1_770_000_200)
      expect(cursor.sequence).to eq(snapshot_until + 200)
      expect(year_states).to eq(2025 => 'done', 2026 => 'done')
    end

    it 'replays the deltas after a late year, restoring the dates it overwrote', :aggregate_failures do
      pds_years['npm'] = [year_entry(2026, snapshot_until, year_2026_shards)]
      pds_not_published['npm'] = [2025]
      pds_deltas['npm'] = [{ delta: snapshot_until + 100, lines: [version_line('a', '1.0.0', 1_740_000_900)] }]
      2.times { run_sync }

      expect(year_states).to eq(2025 => 'missing', 2026 => 'done')
      expect(stored_dates[%w[a 1.0.0]]).to eq(1_740_000_900)
      expect(cursor.sequence).to eq(snapshot_until + 100)

      travel 6.hours
      pds_years['npm'] = [year_entry(2025, snapshot_until + 50, year_2025_shards),
        year_entry(2026, snapshot_until, year_2026_shards)]
      run_sync

      expect(stored_dates[%w[a 1.0.0]]).to eq(1_740_000_000)
      expect(year_states).to eq(2025 => 'replaying', 2026 => 'done')
      expect(cursor.sequence).to eq(snapshot_until + 50)

      run_sync

      expect(stored_dates[%w[a 1.0.0]]).to eq(1_740_000_900)
      expect(cursor.sequence).to eq(snapshot_until + 100)

      run_sync

      expect(year_states).to eq(2025 => 'done', 2026 => 'done')
    end
  end

  context 'with pds storage' do
    let(:pds_years) do
      { 'npm' => [year_entry(2025, snapshot_until, year_2025_shards),
        year_entry(2026, snapshot_until, year_2026_shards)] }
    end

    before do
      stub_registries('npm')
    end

    def year_shard_url(year, index)
      entry = pds_years['npm'].find { |candidate| candidate[:year] == year }
      shard_url('npm', year, entry[:until], entry[:shards][index])
    end

    def shard_reads
      downloads
    end

    def listed_year(year)
      pds_years['npm'].find { |entry| entry[:year] == year }
    end

    def publish_year(entry)
      pds_years['npm'] = [*pds_years['npm'].reject { |listed| listed[:year] == entry[:year] }, entry]
      pds_not_published['npm'] = Array.wrap(pds_not_published['npm']) - [entry[:year]]
      Rails.cache.clear
    end

    def unpublish_year(year)
      pds_years['npm'] = pds_years['npm'].reject { |entry| entry[:year] == year }
      pds_not_published['npm'] = [*pds_not_published['npm'], year]
    end

    def list_shard(year, index, url:)
      entry = listed_year(year)
      entry[:shards] = entry[:shards].map do |shard|
        shard[:shard] == format('%02x', index) ? shard.merge(url: url) : shard
      end
    end

    def withhold_shard(year, index)
      list_shard(year, index, url: nil)
    end

    def publish_corrupt_shard(year, index)
      allow(Gitlab::HTTP).to receive(:get).with(year_shard_url(year, index), any_args)
        .and_return(http_response(200, 'not-a-valid-zstd-archive'))
    end

    def publish_shard(year, index)
      list_shard(year, index, url: :generated)
      allow(Gitlab::HTTP).to receive(:get).with(year_shard_url(year, index), any_args) do |url, **options|
        fake_pds(url, options)
      end
    end

    it_behaves_like 'the calendar-year load flows'
    it_behaves_like 'the calendar-year delta flows'

    it 'fails the run on a corrupt shard and resumes the year after the last committed shard',
      :aggregate_failures do
      publish_corrupt_shard(2025, 1)
      expect { run_sync }.to raise_error(described_class::AllRegistriesFailedError)

      expect(year_states).to eq(2025 => 'loading', 2026 => 'done')
      expect(PackageMetadata::SnapshotYear.find_by(year: 2025).chunk).to eq(0)
      expect(stored_dates.keys).to eq([%w[a 1.0.0], %w[d 1.0.0]])
      expect(cursor.sequence).to eq(snapshot_until)

      publish_corrupt_shard(2025, 0)
      publish_shard(2025, 1)
      run_sync

      expect(year_states).to eq(2025 => 'done', 2026 => 'done')
      expect(stored_dates.keys).to eq([%w[a 1.0.0], %w[b 1.0.0], %w[c 1.0.0], %w[d 1.0.0]])
      expect(cursor.sequence).to eq(snapshot_until)
    end
  end

  context 'with offline storage' do
    include_context 'with a vendored package versions folder'

    before do
      vendor_year(year_entry(2025, snapshot_until, year_2025_shards))
      vendor_year(year_entry(2026, snapshot_until, year_2026_shards))
    end

    def publish_year(entry)
      vendor_year(entry)
    end

    def unpublish_year(year)
      FileUtils.rm_rf(vendored_year_dir(year))
    end

    def withhold_shard(year, index)
      File.delete(vendored_shard_path(year, index))
    end

    def publish_corrupt_shard(year, index)
      File.binwrite(vendored_shard_path(year, index), 'not-a-valid-zstd-archive')
    end

    def publish_shard(year, index)
      vendor_shard(year, index)
    end

    it_behaves_like 'the calendar-year load flows'

    it 'leaves a year with an unreadable shard loading without failing the run and resumes it after the last ' \
      'committed shard', :aggregate_failures do
      publish_corrupt_shard(2025, 1)
      run_sync

      expect(year_states).to eq(2025 => 'loading', 2026 => 'done')
      expect(PackageMetadata::SnapshotYear.find_by(year: 2025).chunk).to eq(0)
      expect(stored_dates.keys).to eq([%w[a 1.0.0], %w[d 1.0.0]])
      expect(cursor.sequence).to eq(snapshot_until)

      publish_corrupt_shard(2025, 0)
      publish_shard(2025, 1)
      run_sync

      expect(year_states).to eq(2025 => 'done', 2026 => 'done')
      expect(stored_dates.keys).to eq([%w[a 1.0.0], %w[b 1.0.0], %w[c 1.0.0], %w[d 1.0.0]])
    end

    it 'keeps loading the other years when a shard of the newest year cannot be read', :aggregate_failures do
      publish_corrupt_shard(2026, 0)

      2.times { run_sync }

      expect(year_states).to eq(2025 => 'done', 2026 => 'loading')
      expect(stored_dates.keys).to eq([%w[a 1.0.0], %w[b 1.0.0], %w[c 1.0.0]])
    end
  end
end
