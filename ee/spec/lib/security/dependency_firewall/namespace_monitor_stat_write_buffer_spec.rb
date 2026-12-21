# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Security::DependencyFirewall::NamespaceMonitorStatWriteBuffer, :clean_gitlab_redis_shared_state,
  feature_category: :dependency_firewall do
  let(:buffer) { described_class.new(buffer_key: 'test_namespace_monitor_stats') }

  def event(namespace_id: 11, category: 0)
    { namespace_id: namespace_id, category: category }
  end

  describe 'keys' do
    def ttl_of(key)
      Gitlab::Redis::SharedState.with { |redis| redis.ttl(key) }
    end

    it 'gives the live and the staged key the same hash tag', :aggregate_failures do
      tag = ->(key) { key[/\{(.+?)\}/, 1] }

      expect(tag.call(buffer.send(:buffer_key))).to be_present
      expect(tag.call(buffer.send(:staged_key))).to eq(tag.call(buffer.send(:buffer_key)))
    end

    it 'sets no TTL on the live or the staged key', :aggregate_failures do
      buffer.add(event)

      expect(ttl_of(buffer.send(:buffer_key))).to eq(-1)

      buffer.stage!

      expect(ttl_of(buffer.send(:staged_key))).to eq(-1)
    end
  end

  describe '#add' do
    it 'counts three events of one group and category in one live field', :aggregate_failures do
      3.times { buffer.add(event) }

      expect(buffer.live_size).to eq(1)

      buffer.stage!

      expect(buffer.staged_batch(10))
        .to contain_exactly(have_attributes(namespace_id: 11, category: 0, events_count: 3))
    end

    it 'keeps one field per group and category' do
      buffer.add(event)
      buffer.add(event(category: 1))
      buffer.add(event(namespace_id: 22))
      buffer.stage!

      expect(buffer.staged_batch(10).map(&:to_a)).to contain_exactly([11, 0, 1], [11, 1, 1], [22, 0, 1])
    end
  end

  describe '#stage!' do
    it 'moves the live counts to the staged hash', :aggregate_failures do
      buffer.add(event)

      buffer.stage!

      expect(buffer.live_size).to eq(0)
      expect(buffer.staged_size).to eq(1)
    end

    it 'adds the live counts to counts left staged by a failed run' do
      buffer.add(event)
      buffer.stage!

      2.times { buffer.add(event) }
      buffer.stage!

      expect(buffer.staged_batch(10)).to contain_exactly(have_attributes(events_count: 3))
    end
  end

  describe '#staged_batch' do
    it 'returns no entries when nothing is staged' do
      expect(buffer.staged_batch(10)).to eq([])
    end

    it 'removes nothing', :aggregate_failures do
      buffer.add(event)
      buffer.stage!

      expect(buffer.staged_batch(10).size).to eq(1)
      expect(buffer.staged_batch(10).size).to eq(1)
    end

    it 'returns at most the limit' do
      3.times { |i| buffer.add(event(namespace_id: i)) }
      buffer.stage!

      expect(buffer.staged_batch(2).size).to eq(2)
    end

    it 'leaves out fields whose count is zero or less' do
      buffer.add(event)
      buffer.stage!
      Gitlab::Redis::SharedState.with do |redis|
        redis.hset(buffer.send(:staged_key), '22:0', 0)
        redis.hset(buffer.send(:staged_key), '33:0', -1)
      end

      expect(buffer.staged_batch(10)).to contain_exactly(have_attributes(namespace_id: 11))
    end
  end

  describe '#remove_staged' do
    it 'deletes a field once its whole count is removed' do
      buffer.add(event)
      buffer.stage!

      buffer.remove_staged(buffer.staged_batch(10))

      expect(buffer.staged_size).to eq(0)
    end

    it 'leaves 2 after removing 3 from a field that a second staging raised to 5' do
      3.times { buffer.add(event) }
      buffer.stage!
      entries = buffer.staged_batch(10)

      2.times { buffer.add(event) }
      buffer.stage!

      buffer.remove_staged(entries)

      expect(buffer.staged_batch(10)).to contain_exactly(have_attributes(events_count: 2))
    end
  end
end
