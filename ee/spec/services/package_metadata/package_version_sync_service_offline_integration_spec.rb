# frozen_string_literal: true

require 'spec_helper'

RSpec.describe PackageMetadata::PackageVersionSyncService, 'from the vendored directory',
  :use_clean_rails_memory_store_caching, feature_category: :software_composition_analysis do
  include_context 'with a fake package versions PDS'
  include_context 'with a vendored package versions folder'

  let(:snapshot_until) { 1_764_000_000 }

  around do |example|
    travel_to(Time.utc(2026, 12, 1, 12)) { example.run }
  end

  before do
    allow(described_class).to receive(:start_year).and_return(2025)

    vendor_year(year_entry(2025, snapshot_until, [
      shard(0, version_line('a', '1.0.0', 1_740_000_000)),
      shard(1, version_line('b', '1.0.0', 1_740_000_000)),
      shard(2, version_line('c', '1.0.0', 1_740_000_000))
    ]))
    vendor_year(year_entry(2026, snapshot_until, [shard(0, version_line('d', '1.0.0', 1_770_000_000))]))
  end

  def listing_cached?(year)
    Rails.cache.exist?(['package_metadata', 'package_versions', 'snapshot_year', vendor_dir, 'npm', year])
  end

  it 'marks a year with an invalid checkpoint missing and loads the others', :aggregate_failures do
    File.write(File.join(vendored_year_dir(2025), 'checkpoint.json'), { until: 'soon', shards: 3 }.to_json)

    run_sync

    expect(year_states).to eq(2025 => 'missing', 2026 => 'done')
    expect(PackageMetadata::SnapshotYear.find_by(year: 2025).next_retry_at).to be_present
    expect(stored_versions).to eq([%w[d 1.0.0]])
  end

  it 'reads the year folder again on every run without caching it, so a re-copied year is picked up',
    :aggregate_failures do
    File.binwrite(vendored_shard_path(2025, 1), 'not-a-valid-zstd-archive')
    run_sync

    expect(year_states).to eq(2025 => 'loading', 2026 => 'done')
    expect(listing_cached?(2025)).to be(false)

    vendor_year(year_entry(2025, snapshot_until + 100, [shard(0, version_line('e', '1.0.0', 1_740_000_000))]))
    run_sync

    expect(year_states).to eq(2025 => 'done', 2026 => 'done')
    expect(PackageMetadata::SnapshotYear.find_by(year: 2025).snapshot_until).to eq(snapshot_until + 100)
    expect(stored_versions).to include(%w[e 1.0.0])
    expect(Gitlab::HTTP).not_to have_received(:get)
    expect(CloudConnector::Tokens).not_to have_received(:get)
  end
end
