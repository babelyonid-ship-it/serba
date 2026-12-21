# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Security::DependencyFirewall::CachedPackagesVerdictCache, :clean_gitlab_redis_cache,
  feature_category: :dependency_firewall do
  using RSpec::Parameterized::TableSyntax

  let(:project) { build_stubbed(:project) }
  let(:user) { build_stubbed(:user) }

  let(:packages) do
    [{ ecosystem: 'npm', name: 'lodash', version: '4.17.21' }, { ecosystem: 'npm', name: 'left-pad', version: '1.3.0' }]
  end

  let(:entry) do
    described_class::Entry.new(
      policy_fingerprint: 'abc',
      data_version: [['licenses', 'npm', 'v2', 1_700_000_000, 3]],
      verdict: {
        outcome: :blocked,
        evaluated: 2,
        findings: [{ ecosystem: 'npm', name: 'lodash', version: '4.17.21', outcome: :blocked, reason: 'denied' }]
      }
    )
  end

  subject(:cache) { described_class.new(project: project, user: user, packages: packages) }

  def redis_key
    Gitlab::Redis::Cache.with { |redis| redis.scan_each(match: 'dependency_firewall:cached_packages_verdict:*').first }
  end

  describe '#read' do
    it 'returns nil when nothing is stored' do
      expect(cache.read).to be_nil
    end

    it 'returns what was written, with symbols restored' do
      cache.write(entry)

      expect(cache.read).to eq(entry)
    end

    it 'returns a verdict with no findings' do
      allowed = entry.dup.tap { |e| e.verdict = { outcome: :allowed, evaluated: 2, findings: [] } }
      cache.write(allowed)

      expect(cache.read).to eq(allowed)
    end

    it 'finds the entry whatever order the packages are listed in' do
      cache.write(entry)

      expect(described_class.new(project: project, user: user, packages: packages.reverse).read).to eq(entry)
    end

    it 'shares the entry between users when none is given', :aggregate_failures do
      described_class.new(project: project, packages: packages).write(entry)

      expect(described_class.new(project: project, packages: packages).read).to eq(entry)
      expect(cache.read).to be_nil
    end

    it 'does not confuse a package whose fields mimic a different set' do
      pair = [{ ecosystem: 'npm', name: 'a', version: '1' }, { ecosystem: 'npm', name: 'b', version: '2' }]
      crafted = [{ ecosystem: 'npm', name: 'a', version: "1\nnpm\u0000b\u00002" }]
      described_class.new(project: project, packages: crafted).write(entry)

      expect(described_class.new(project: project, packages: pair).read).to be_nil
    end

    where(:attribute) { %i[project user packages] }

    with_them do
      it 'does not return the entry of a different key' do
        different = {
          project: build_stubbed(:project),
          user: build_stubbed(:user),
          packages: packages.first(1)
        }
        cache.write(entry)

        other = described_class.new(**{ project: project, user: user, packages: packages },
attribute => different[attribute])

        expect(other.read).to be_nil
      end
    end

    where(:stored_value) do
      [
        'not json',
        '1',
        '{}',
        '{"policy_fingerprint":"a","data_version":[],"verdict":{"outcome":"nope","evaluated":1,"findings":[]}}',
        '{"policy_fingerprint":"a","data_version":[],"verdict":{"outcome":"blocked","evaluated":1,"findings":[{}]}}'
      ]
    end

    with_them do
      it 'treats an unreadable entry as a miss', :aggregate_failures do
        cache.write(entry)
        Gitlab::Redis::Cache.with { |redis| redis.set(redis_key, stored_value) }

        expect(Gitlab::ErrorTracking).to receive(:track_exception).with(anything, project_id: project.id)
        expect(cache.read).to be_nil
      end
    end

    context 'when Redis is unavailable' do
      where(:error) { [Redis::CannotConnectError, RedisClient::ConnectionError, ConnectionPool::TimeoutError] }

      with_them do
        before do
          allow(Gitlab::Redis::Cache).to receive(:with).and_raise(error)
        end

        it 'tracks the error and returns nil', :aggregate_failures do
          expect(Gitlab::ErrorTracking).to receive(:track_exception)
            .with(instance_of(error), project_id: project.id)

          expect(cache.read).to be_nil
        end
      end
    end
  end

  describe '#write' do
    it 'stores the entry under the v2 key' do
      cache.write(entry)

      expect(redis_key).to start_with("dependency_firewall:cached_packages_verdict:v2:#{project.id}:#{user.id}:")
    end

    it 'expires the entry after the TTL' do
      cache.write(entry)

      ttl = Gitlab::Redis::Cache.with { |redis| redis.ttl(redis_key) }

      expect(ttl).to be_within(5).of(described_class::TTL.to_i)
    end

    context 'when Redis is unavailable' do
      before do
        allow(Gitlab::Redis::Cache).to receive(:with).and_raise(Redis::CannotConnectError)
      end

      it 'tracks the error without raising', :aggregate_failures do
        expect(Gitlab::ErrorTracking).to receive(:track_exception)
          .with(instance_of(Redis::CannotConnectError), project_id: project.id)

        expect { cache.write(entry) }.not_to raise_error
      end
    end
  end
end
