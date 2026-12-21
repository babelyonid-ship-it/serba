# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::Geo::ContainerRepositoryBlobSource, :clean_gitlab_redis_cache, feature_category: :geo_replication do
  let(:digest) { "sha256:#{'ab12' * 16}" }
  let(:week_start) { Time.zone.at(100 * 1.week.to_i) }

  describe '.record' do
    it 'writes the field and refreshes the key expiry', :aggregate_failures do
      key = "#{described_class::KEY_PREFIX}:#{Time.current.to_i / described_class::GENERATION_LENGTH.to_i}:ab12"
      field = 'ab12' * 3

      described_class.record(digest, 7)
      Gitlab::Redis::Cache.with { |redis| redis.expire(key, 100) }
      described_class.record(digest, 7)

      Gitlab::Redis::Cache.with do |redis|
        expect(redis.hget(key, field)).to eq('7')
        expect(redis.ttl(key)).to be > 100
      end
    end
  end

  describe '.find' do
    it 'finds a recorded digest' do
      described_class.record(digest, 7)

      expect(described_class.find(digest)).to eq(7)
    end

    it 'returns nil for an unknown digest' do
      expect(described_class.find(digest)).to be_nil
    end

    it 'keeps the last writer' do
      described_class.record(digest, 7)
      described_class.record(digest, 8)

      expect(described_class.find(digest)).to eq(8)
    end

    it 'reads one generation when the current one holds the digest' do
      described_class.record(digest, 7)

      Gitlab::Redis::Cache.with do |redis|
        expect(redis).to receive(:hget).once.and_call_original

        expect(described_class.find(digest)).to eq(7)
      end
    end

    it 'reads the previous generation' do
      travel_to(week_start) { described_class.record(digest, 7) }

      travel_to(week_start + 8.days) do
        expect(described_class.find(digest)).to eq(7)
      end
    end

    it 'forgets after two generations' do
      travel_to(week_start) { described_class.record(digest, 7) }

      travel_to(week_start + 15.days) do
        expect(described_class.find(digest)).to be_nil
      end
    end

    it 'keeps digests in one bucket apart by their field' do
      first = "sha256:ab12#{'0' * 12}#{'1' * 48}"
      second = "sha256:ab12#{'f' * 12}#{'1' * 48}"

      described_class.record(first, 7)
      described_class.record(second, 8)

      expect(described_class.find(first)).to eq(7)
      expect(described_class.find(second)).to eq(8)
    end
  end
end
