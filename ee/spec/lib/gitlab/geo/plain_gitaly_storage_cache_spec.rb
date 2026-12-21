# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::Geo::PlainGitalyStorageCache, :geo, :request_store, :use_clean_rails_memory_store_caching,
  feature_category: :geo_replication do
  let(:storage) { 'default' }
  let(:other_storage) { 'other' }
  let(:address) { 'unix:/tmp/gitaly.sock' }

  before do
    allow(Gitlab::GitalyClient).to receive(:gitaly_address).and_call_original
    allow(Gitlab::GitalyClient).to receive(:gitaly_address).with(storage).and_return(address)
    allow(Gitlab::GitalyClient).to receive(:gitaly_address).with(other_storage).and_return(address)
  end

  describe '.cached?' do
    it 'is false before anything is written' do
      expect(described_class.cached?(storage)).to be(false)
    end

    it 'is true after a write', :aggregate_failures do
      described_class.write(storage)

      expect(described_class.cached?(storage)).to be(true)
      expect(described_class.cached?(other_storage)).to be(false)
    end

    it 'misses when the storage has a different Gitaly address', :aggregate_failures do
      described_class.write(storage)

      expect(described_class.cached?(storage)).to be(true)

      allow(Gitlab::GitalyClient).to receive(:gitaly_address).with(storage).and_return('tcp://other-gitaly:8075')

      expect(described_class.cached?(storage)).to be(false)
    end

    it 'does not use the address that may route through gitway' do
      expect(Gitlab::GitalyClient).not_to receive(:address)

      described_class.write(storage)
      described_class.cached?(storage)
    end

    it 'backfills L1 for a minute when only L2 has the entry', :aggregate_failures do
      described_class.write(storage)
      Gitlab::ProcessMemoryCache.cache_backend.clear

      expect(Gitlab::Geo.l1_cache).to receive(:write)
        .with(a_string_matching(/\Areplica_comparison_plain_gitaly:default:/), true, expires_in: 1.minute)
        .and_call_original

      expect(described_class.cached?(storage)).to be(true)

      expect(Gitlab::Geo.l2_cache).not_to receive(:read)
      expect(described_class.cached?(storage)).to be(true)
    end

    context 'when the lookup raises' do
      [
        RuntimeError.new('storage not found: "default"'),
        URI::InvalidURIError.new('bad uri'),
        Redis::CannotConnectError.new('down')
      ].each do |error|
        it "returns false and logs a warning for #{error.class}", :aggregate_failures do
          allow(Gitlab::GitalyClient).to receive(:gitaly_address).with(storage).and_raise(error)

          expect(Gitlab::Geo::Logger).to receive(:warn).with(a_hash_including(
            message: 'Plain Gitaly storage cache lookup failed',
            class: 'Gitlab::Geo::PlainGitalyStorageCache',
            storage: storage,
            'error_type' => error.class.name
          ))

          expect(described_class.cached?(storage)).to be(false)
        end
      end
    end
  end

  describe '.write' do
    it 'stores the entry for 24 hours in L2 and for a minute in L1', :aggregate_failures do
      expect(Gitlab::Geo.l2_cache).to receive(:write)
        .with(a_string_matching(/\Areplica_comparison_plain_gitaly:default:[0-9a-f]{64}\z/), true,
          expires_in: 24.hours).and_call_original
      expect(Gitlab::Geo.l1_cache).to receive(:write)
        .with(a_string_matching(/\Areplica_comparison_plain_gitaly:default:/), true, expires_in: 1.minute)
        .and_call_original

      described_class.write(storage)
    end

    it 'serves from L1 within a minute' do
      described_class.write(storage)

      expect(Gitlab::Geo.l2_cache).not_to receive(:read)

      expect(described_class.cached?(storage)).to be(true)
    end

    it 'falls back to L2 once the L1 entry has lapsed' do
      described_class.write(storage)

      travel_to(2.minutes.from_now) do
        expect(Gitlab::Geo.l2_cache).to receive(:read).and_call_original

        expect(described_class.cached?(storage)).to be(true)
      end
    end

    it 'keeps the L2 entry for 24 hours and then drops it', :aggregate_failures do
      described_class.write(storage)

      travel_to(23.hours.from_now) do
        Gitlab::ProcessMemoryCache.cache_backend.clear

        expect(described_class.cached?(storage)).to be(true)
      end

      travel_to(25.hours.from_now) do
        Gitlab::ProcessMemoryCache.cache_backend.clear

        expect(described_class.cached?(storage)).to be(false)
      end
    end

    context 'when the write raises' do
      it 'returns nil and logs a warning when the Redis write fails', :aggregate_failures do
        error = Redis::CannotConnectError.new('down')
        allow(Gitlab::Geo.l2_cache).to receive(:write).and_raise(error)

        expect(Gitlab::Geo::Logger).to receive(:warn).with(a_hash_including(
          message: 'Plain Gitaly storage cache write failed',
          class: 'Gitlab::Geo::PlainGitalyStorageCache',
          storage: storage,
          'error_type' => error.class.name
        ))

        expect(described_class.write(storage)).to be_nil
      end

      it 'returns nil and logs a warning when the storage address cannot be resolved', :aggregate_failures do
        error = RuntimeError.new('storage not found: "default"')
        allow(Gitlab::GitalyClient).to receive(:gitaly_address).with(storage).and_raise(error)

        expect(Gitlab::Geo::Logger).to receive(:warn).with(a_hash_including(
          message: 'Plain Gitaly storage cache write failed',
          storage: storage,
          'error_type' => 'RuntimeError'
        ))

        expect(described_class.write(storage)).to be_nil
      end
    end
  end

  describe '.expire' do
    it 'clears L1 and L2', :aggregate_failures do
      described_class.write(storage)

      expect(described_class.cached?(storage)).to be(true)

      described_class.expire(storage)

      expect(described_class.cached?(storage)).to be(false)

      Gitlab::ProcessMemoryCache.cache_backend.clear

      expect(described_class.cached?(storage)).to be(false)
    end

    it 'keeps other storages cached', :aggregate_failures do
      described_class.write(storage)
      described_class.write(other_storage)

      described_class.expire(storage)

      expect(described_class.cached?(storage)).to be(false)
      expect(described_class.cached?(other_storage)).to be(true)
    end

    context 'when the expiry raises' do
      it 'returns nil and logs a warning when the Redis expiry fails', :aggregate_failures do
        error = Redis::CannotConnectError.new('down')
        allow(Gitlab::Geo.l2_cache).to receive(:expire).and_raise(error)

        expect(Gitlab::Geo::Logger).to receive(:warn).with(a_hash_including(
          message: 'Plain Gitaly storage cache expiry failed',
          class: 'Gitlab::Geo::PlainGitalyStorageCache',
          storage: storage,
          'error_type' => error.class.name
        ))

        expect(described_class.expire(storage)).to be_nil
      end

      it 'returns nil and logs a warning when the storage address cannot be resolved', :aggregate_failures do
        error = RuntimeError.new('storage not found: "default"')
        allow(Gitlab::GitalyClient).to receive(:gitaly_address).with(storage).and_raise(error)

        expect(Gitlab::Geo::Logger).to receive(:warn).with(a_hash_including(
          message: 'Plain Gitaly storage cache expiry failed',
          storage: storage,
          'error_type' => 'RuntimeError'
        ))

        expect(described_class.expire(storage)).to be_nil
      end
    end
  end
end
